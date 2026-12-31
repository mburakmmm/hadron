const std = @import("std");
const ids = @import("../core/ids.zig");
const target_mod = @import("../target/target.zig");
const aarch64_abi = @import("../targets/aarch64/abi.zig");

pub const RegClass = enum(u8) {
    gpr32,
    gpr64,
    fp32,
    fp64,
    vec128,
    /// 256-bit AVX register (x86-64 ymm); never produced for AArch64.
    vec256,
    flags,
};

pub const VReg = ids.TypedId(struct {});
pub const MBlockId = ids.TypedId(struct {});
pub const MInstId = ids.TypedId(struct {});

pub const Reg = union(enum) {
    vreg: VReg,
    preg: aarch64_abi.PReg,

    pub fn eql(a: Reg, b: Reg) bool {
        const Tag = std.meta.Tag(Reg);
        if (@as(Tag, a) != @as(Tag, b)) return false;
        return switch (a) {
            .vreg => |va| VReg.eql(va, b.vreg),
            .preg => |pa| aarch64_abi.PReg.eql(pa, b.preg),
        };
    }
};

pub const OperandRole = enum(u8) {
    use,
    def,
    early_clobber_def,
    tied_def_use,
};

pub const OperandConstraint = union(enum) {
    any_in_class: RegClass,
    fixed: aarch64_abi.PReg,
    tied_to: u8,
};

pub const MOperandKind = union(enum) {
    reg: Reg,
    /// 4-byte alignment keeps `MOperand`, the largest pool of a function, at 16 instead of 24 bytes.
    imm_i64: i64 align(4),
    imm_u64: u64 align(4),
    block: MBlockId,
    symbol: ids.SymbolId,
    frame_slot: u32,
};

pub const MOperand = struct {
    kind: MOperandKind,
    role: OperandRole,
    constraint: OperandConstraint,

    comptime {
        std.debug.assert(@sizeOf(MOperand) == 16);
    }
};

pub const MOp = enum(u16) {
    nop,
    copy,
    const_int,
    const_fp,
    spill_store,
    spill_reload,
    jump,
    branch_cond,
    /// P6.R9, see `switch_lower.zig`: `[use address, imm number of targets, block..., imm target number
    /// per entry...]`. The offsets follow the jump, and the `switch_target` of the back end, earlier in
    /// the same block, computes the address from them.
    jump_table,
    /// M05P/P3.1 fused compare and conditional branch: `[block then, block else, <compare operands>]`
    /// where `target_opcode` names the target's flag-setting compare (its operand layout without
    /// the boolean result). Produced only by `branch_fuse.run`; clobbers flags.
    cmp_branch,
    call,
    ret,
    trap,
    target_op,
};

pub const MInst = struct {
    op: MOp,
    target_opcode: u16 = 0,
    operands: ids.IndexSpan = .empty,
    clobber_gpr_mask: u32 = 0,
    clobber_fp_mask: u32 = 0,
    clobbers_flags: bool = false,
    is_terminator: bool = false,
    is_call: bool = false,
    /// P6.R3: this call may become a jump when its result is returned at once (`tail_call.zig`).
    may_tail: bool = false,
    /// A `tailcall` of the program: it becomes a jump at every level, or the function is refused.
    must_tail: bool = false,
    /// M06/R02e: a call with `roots`. Its operands of kind `frame_slot` hold them.
    safepoint: bool = false,
    has_side_effects: bool = false,
    /// M05P/P2.3 two-address hint: operand index (into this instruction's operands) of the use the
    /// allocator should try to place in the same register as operand 0 (the def), 0 = none. A hint
    /// only: the emitter must accept every assignment the operand roles allow.
    tie_src: u8 = 0,
    /// The use at `tie_src + 1` is an equally good partner (commutative operation).
    tie_commutes: bool = false,
    /// P5.3: operand index of a use that is read after operand 0, a plain def, is written (`dst = a;
    /// dst -= b` reads `b` late); 0 = none. The def may share a register with every other use but
    /// not with this one.
    late_src: u8 = 0,
    /// P5.3: a load whose address the next instruction takes as its memory operand
    /// (`targets/x86_64/mem_fold.zig`).
    folded: bool = false,
};

pub const MEdge = struct {
    target: MBlockId,
    args: ids.IndexSpan = .empty,
};

pub const MBlock = struct {
    /// Holds the copies of a split forward edge and may stand behind its target in the layout: its
    /// jump back there is no loop (P6.R4).
    forward_split: bool = false,
    /// Starts a loop with its test, which compares a value that grows or shrinks by a constant per
    /// trip (`jump_thread.isCounted`).
    counted_loop: bool = false,
    params: std.ArrayList(VReg) = .empty,
    insts: std.ArrayList(MInstId) = .empty,
    succ_edges: std.ArrayList(MEdge) = .empty,

    pub fn deinit(self: *MBlock, allocator: std.mem.Allocator) void {
        self.params.deinit(allocator);
        self.insts.deinit(allocator);
        self.succ_edges.deinit(allocator);
    }
};

pub const FrameSlotKind = enum(u8) {
    local,
    spill,
};

pub const FrameSlot = struct {
    size: u32,
    @"align": u32,
    offset: i32 = 0,
    kind: FrameSlotKind = .local,
};

/// Machine-level IR for one function with explicit operand roles, constraints, and clobbers.
pub const MFunction = struct {
    allocator: std.mem.Allocator,
    name: ids.SymbolId,
    vregs: std.ArrayList(RegClass) = .empty,
    blocks: std.ArrayList(MBlock) = .empty,
    block_order: std.ArrayList(MBlockId) = .empty,
    insts: std.ArrayList(MInst) = .empty,
    /// M06/R02d: `SourceSpan.loc` of every instruction, kept with `has_locs` only. New ones get `cur_loc`.
    locs: std.ArrayList(u32) = .empty,
    has_locs: bool = false,
    cur_loc: u32 = 0,
    /// Of the function itself.
    func_loc: u32 = 0,
    operand_pool: std.ArrayList(MOperand) = .empty,
    edge_arg_pool: std.ArrayList(VReg) = .empty,
    frame_slots: std.ArrayList(FrameSlot) = .empty,
    outgoing_arg_bytes: u32 = 0,
    has_calls: bool = false,
    /// P5.3: the allocator also hands out the third spill scratch (x15 on AArch64), so the emitter
    /// has only the two others for temporaries.
    third_scratch_lent: bool = false,
    /// P6.R14: some instruction is a link of a carry chain (`carry_link.zig`).
    has_carry_links: bool = false,
    /// The function hands out addresses inside its own frame (`stackalloc`).
    frame_exposed: bool = false,
    /// Whether some call has `must_tail`.
    has_tail_calls: bool = false,
    /// Code for an ELF shared library (`Module.needsGot`).
    shared: bool = false,
    /// P6.R3: the block that sets up the frame when the early returns need none (`shrink_wrap.zig`).
    prologue_at: ?MBlockId = null,
    /// Registers used in front of it: they must not get a call-preserved register.
    early_vregs: std.ArrayList(VReg) = .empty,

    pub fn init(allocator: std.mem.Allocator, name: ids.SymbolId) MFunction {
        return .{
            .allocator = allocator,
            .name = name,
        };
    }

    pub fn deinit(self: *MFunction) void {
        for (self.blocks.items) |*blk| {
            blk.deinit(self.allocator);
        }
        self.vregs.deinit(self.allocator);
        self.blocks.deinit(self.allocator);
        self.block_order.deinit(self.allocator);
        self.insts.deinit(self.allocator);
        self.locs.deinit(self.allocator);
        self.operand_pool.deinit(self.allocator);
        self.edge_arg_pool.deinit(self.allocator);
        self.frame_slots.deinit(self.allocator);
        self.early_vregs.deinit(self.allocator);
    }

    pub fn newVReg(self: *MFunction, class: RegClass) !VReg {
        const id = try VReg.fromIndex(self.vregs.items.len);
        try self.vregs.append(self.allocator, class);
        return id;
    }

    pub fn createBlock(self: *MFunction) !MBlockId {
        const id = try MBlockId.fromIndex(self.blocks.items.len);
        try self.blocks.ensureUnusedCapacity(self.allocator, 1);
        try self.block_order.ensureUnusedCapacity(self.allocator, 1);
        self.blocks.appendAssumeCapacity(.{});
        self.block_order.appendAssumeCapacity(id);
        return id;
    }

    pub fn addBlockParam(self: *MFunction, block_id: MBlockId, class: RegClass) !VReg {
        const vreg = try self.newVReg(class);
        try self.blocks.items[block_id.toIndex().?].params.append(self.allocator, vreg);
        return vreg;
    }

    pub fn addFrameSlot(self: *MFunction, size: u32, @"align": u32) !u32 {
        const idx: u32 = @intCast(self.frame_slots.items.len);
        try self.frame_slots.append(self.allocator, .{ .size = size, .@"align" = @"align", .kind = .local });
        return idx;
    }

    pub fn addSpillSlot(self: *MFunction, size: u32, @"align": u32) !u32 {
        const idx: u32 = @intCast(self.frame_slots.items.len);
        try self.frame_slots.append(self.allocator, .{ .size = size, .@"align" = @"align", .kind = .spill });
        return idx;
    }

    pub fn locOf(self: *const MFunction, id: MInstId) u32 {
        return if (self.has_locs) self.locs.items[id.toIndex().?] else 0;
    }

    /// Instructions made from now on do the work of `id`.
    pub fn madeFor(self: *MFunction, id: MInstId) void {
        self.cur_loc = self.locOf(id);
    }

    pub fn createInst(self: *MFunction, inst: MInst, operands: []const MOperand) !MInstId {
        const id = try MInstId.fromIndex(self.insts.items.len);
        const start: u32 = @intCast(self.operand_pool.items.len);
        try self.operand_pool.ensureUnusedCapacity(self.allocator, operands.len);
        try self.insts.ensureUnusedCapacity(self.allocator, 1);
        if (self.has_locs) try self.locs.append(self.allocator, self.cur_loc);
        self.operand_pool.appendSliceAssumeCapacity(operands);
        var copy_inst = inst;
        copy_inst.operands = .{ .start = start, .len = @intCast(operands.len) };
        self.insts.appendAssumeCapacity(copy_inst);
        return id;
    }

    pub fn appendInst(self: *MFunction, block_id: MBlockId, inst: MInst, operands: []const MOperand) !MInstId {
        const id = try self.createInst(inst, operands);
        try self.blocks.items[block_id.toIndex().?].insts.append(self.allocator, id);
        return id;
    }

    pub fn addEdge(self: *MFunction, from_block: MBlockId, to_block: MBlockId, args: []const VReg) !void {
        const start: u32 = @intCast(self.edge_arg_pool.items.len);
        try self.edge_arg_pool.appendSlice(self.allocator, args);
        try self.blocks.items[from_block.toIndex().?].succ_edges.append(self.allocator, .{
            .target = to_block,
            .args = .{ .start = start, .len = @intCast(args.len) },
        });
    }

    pub fn instOperands(self: *const MFunction, inst_id: MInstId) []const MOperand {
        const inst = self.insts.items[inst_id.toIndex().?];
        return inst.operands.slice(MOperand, self.operand_pool.items);
    }

    pub fn edgeArgs(self: *const MFunction, edge: MEdge) []const VReg {
        return edge.args.slice(VReg, self.edge_arg_pool.items);
    }
};

pub const VerifyMirOptions = struct {
    require_no_block_params: bool = false,
    require_allocated: bool = false,
    target_abi: ?target_mod.Abi = null,
};

pub const VerifyMirError = error{
    EmptyFunction,
    InvalidBlock,
    InvalidInst,
    InvalidVReg,
    InvalidFrameSlot,
    MissingTerminator,
    InstAfterTerminator,
    EdgeArityMismatch,
    BlockParamsNotLowered,
    VirtualRegRemaining,
    InvalidConstraint,
    ReservedRegisterUsed,
    ConstraintViolation,
};

/// Verifies structural, CFG, operand-constraint, and lowering invariants of an `MFunction`.
pub fn verifyMir(mfunc: *const MFunction, opts: VerifyMirOptions) VerifyMirError!void {
    if (mfunc.block_order.items.len == 0) return error.EmptyFunction;

    for (mfunc.block_order.items) |blk_id| {
        const b_idx = blk_id.toIndex() orelse return error.InvalidBlock;
        if (b_idx >= mfunc.blocks.items.len) return error.InvalidBlock;
        const blk = &mfunc.blocks.items[b_idx];

        if (opts.require_no_block_params and blk.params.items.len > 0) {
            return error.BlockParamsNotLowered;
        }
        for (blk.params.items) |bp| {
            const v_idx = bp.toIndex() orelse return error.InvalidVReg;
            if (v_idx >= mfunc.vregs.items.len) return error.InvalidVReg;
        }

        if (blk.insts.items.len == 0) return error.MissingTerminator;
        for (blk.insts.items, 0..) |inst_id, i_pos| {
            const i_idx = inst_id.toIndex() orelse return error.InvalidInst;
            if (i_idx >= mfunc.insts.items.len) return error.InvalidInst;
            const inst = mfunc.insts.items[i_idx];

            if (i_pos + 1 < blk.insts.items.len and inst.is_terminator) {
                return error.InstAfterTerminator;
            }
            if (i_pos + 1 == blk.insts.items.len and !inst.is_terminator) {
                return error.MissingTerminator;
            }

            const ops = mfunc.instOperands(inst_id);
            for (ops) |op| {
                switch (op.kind) {
                    .reg => |r| switch (r) {
                        .vreg => |vr| {
                            if (opts.require_allocated) return error.VirtualRegRemaining;
                            const v_idx = vr.toIndex() orelse return error.InvalidVReg;
                            if (v_idx >= mfunc.vregs.items.len) return error.InvalidVReg;
                        },
                        .preg => |p| {
                            if (opts.require_allocated) {
                                if (opts.target_abi == .apple_arm64 and aarch64_abi.PReg.eql(p, aarch64_abi.PReg.platform_x18)) {
                                    return error.ReservedRegisterUsed;
                                }
                                switch (op.constraint) {
                                    .fixed => |fp| {
                                        if (!aarch64_abi.PReg.eql(p, fp)) return error.ConstraintViolation;
                                    },
                                    .tied_to => |idx| {
                                        if (idx >= ops.len) return error.InvalidConstraint;
                                        if (ops[idx].kind != .reg or ops[idx].kind.reg != .preg) return error.ConstraintViolation;
                                        if (!aarch64_abi.PReg.eql(p, ops[idx].kind.reg.preg)) return error.ConstraintViolation;
                                    },
                                    .any_in_class => {},
                                }
                            }
                        },
                    },
                    .block => |tb| {
                        const tb_idx = tb.toIndex() orelse return error.InvalidBlock;
                        if (tb_idx >= mfunc.blocks.items.len) return error.InvalidBlock;
                    },
                    .frame_slot => |slot| {
                        if (slot >= mfunc.frame_slots.items.len) return error.InvalidFrameSlot;
                    },
                    else => {},
                }
                if (op.constraint == .tied_to) {
                    if (op.constraint.tied_to >= ops.len) return error.InvalidConstraint;
                }
            }
        }

        for (blk.succ_edges.items) |edge| {
            const t_idx = edge.target.toIndex() orelse return error.InvalidBlock;
            if (t_idx >= mfunc.blocks.items.len) return error.InvalidBlock;
            const args = mfunc.edgeArgs(edge);
            if (opts.require_no_block_params and args.len > 0) return error.BlockParamsNotLowered;
            if (args.len != mfunc.blocks.items[t_idx].params.items.len) return error.EdgeArityMismatch;
            for (args) |arg_v| {
                const v_idx = arg_v.toIndex() orelse return error.InvalidVReg;
                if (v_idx >= mfunc.vregs.items.len) return error.InvalidVReg;
            }
        }
    }
}

test "mir construction and structural verification" {
    var mf = MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    const b1 = try mf.createBlock();
    const p = try mf.addBlockParam(b1, .gpr64);
    const v0 = try mf.newVReg(.gpr64);

    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 42 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{
        .{ .kind = .{ .block = b1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.addEdge(b0, b1, &.{v0});

    _ = try mf.appendInst(b1, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = p } }, .role = .use, .constraint = .{ .fixed = aarch64_abi.PReg.gpr(0) } },
    });

    try verifyMir(&mf, .{});
    try std.testing.expectError(error.BlockParamsNotLowered, verifyMir(&mf, .{ .require_no_block_params = true }));
    try std.testing.expectError(error.VirtualRegRemaining, verifyMir(&mf, .{ .require_allocated = true }));
}
