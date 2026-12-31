//! M06/R02e: the references of a call with `roots` lie in the frame while the callee runs, where the
//! collector finds and changes them (`codegen/stack_map.zig`). The selectors store them in front of
//! the call and load them behind it. The slots are shared by all calls of the function.
const std = @import("std");
const ids = @import("../core/ids.zig");
const mir = @import("mir.zig");

pub const Roots = struct {
    slots: std.ArrayList(u32) = .empty,
    /// What each slot holds in `block`: only calls with roots change it.
    holds: std.ArrayList(ids.ValueId) = .empty,
    block: ?mir.MBlockId = null,

    pub fn deinit(self: *Roots, allocator: std.mem.Allocator) void {
        self.slots.deinit(allocator);
        self.holds.deinit(allocator);
    }

    /// Whether slot `k` already holds `value` (null: no SSA value) at the end of `block`.
    pub fn has(self: *Roots, block: mir.MBlockId, k: usize, value: ?ids.ValueId) bool {
        if (self.block == null or !mir.MBlockId.eql(self.block.?, block)) {
            self.block = block;
            @memset(self.holds.items, .invalid);
        }
        return value != null and k < self.holds.items.len and ids.ValueId.eql(self.holds.items[k], value.?);
    }

    pub fn store(self: *Roots, mf: *mir.MFunction, block: mir.MBlockId, k: usize, reg: mir.VReg) !void {
        while (self.slots.items.len <= k) {
            try self.slots.append(mf.allocator, try mf.addFrameSlot(8, 8));
            try self.holds.append(mf.allocator, .invalid);
        }
        _ = try mf.appendInst(block, .{ .op = .spill_store, .has_side_effects = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = reg } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            self.operand(k),
        });
    }

    pub fn operand(self: *const Roots, k: usize) mir.MOperand {
        return .{ .kind = .{ .frame_slot = self.slots.items[k] }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
    }

    /// Behind the call: `reg` becomes what slot `k` holds then, the SSA value `value`.
    pub fn load(self: *Roots, mf: *mir.MFunction, block: mir.MBlockId, k: usize, reg: mir.VReg, value: ids.ValueId) !void {
        self.holds.items[k] = value;
        _ = try mf.appendInst(block, .{ .op = .spill_reload }, &.{
            .{ .kind = .{ .reg = .{ .vreg = reg } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            self.operand(k),
        });
    }

    /// Behind the last instruction: a reference that goes from call to call stays in its slot, so
    /// nothing uses the loads in between.
    pub fn finish(self: *const Roots, mf: *mir.MFunction) error{OutOfMemory}!void {
        if (self.slots.items.len == 0) return;
        const used = try mf.allocator.alloc(bool, mf.vregs.items.len);
        defer mf.allocator.free(used);
        @memset(used, false);
        for (mf.operand_pool.items) |o| if (o.role != .def and o.kind == .reg and o.kind.reg == .vreg) {
            used[o.kind.reg.vreg.toIndex().?] = true;
        };
        for (mf.edge_arg_pool.items) |v| used[v.toIndex().?] = true;
        for (mf.blocks.items) |*blk| {
            var n: usize = 0;
            for (blk.insts.items) |iid| {
                const inst = mf.insts.items[iid.toIndex().?];
                if (inst.op == .spill_reload and !used[mf.instOperands(iid)[0].kind.reg.vreg.toIndex().?]) continue;
                blk.insts.items[n] = iid;
                n += 1;
            }
            blk.insts.shrinkRetainingCapacity(n);
        }
    }
};
