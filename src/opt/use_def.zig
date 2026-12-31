const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");

pub const UseKind = enum {
    inst_operand,
    rich_operand,
    jump_edge_arg,
    branch_then_arg,
    branch_else_arg,
    switch_default_arg,
    switch_case_arg,
};

pub const UseSite = struct {
    inst: ids.InstId,
    kind: UseKind,
    slot: u32,
    aux: u32 = 0, // case index for switch_case_arg
};

/// Dense CSR def-use table mapping every `ValueId` to all alive instruction, rich-operand, and edge-argument use sites.
pub const UseDefAnalysis = struct {
    num_values: u32,
    use_offsets: []u32,
    uses: []UseSite,

    pub fn deinit(self: *UseDefAnalysis, allocator: std.mem.Allocator) void {
        allocator.free(self.use_offsets);
        allocator.free(self.uses);
    }

    pub fn usesOf(self: *const UseDefAnalysis, val: ids.ValueId) []const UseSite {
        const idx = val.toIndex() orelse return &.{};
        if (idx >= self.num_values) return &.{};
        return self.uses[self.use_offsets[idx]..self.use_offsets[idx + 1]];
    }

    pub fn useCount(self: *const UseDefAnalysis, val: ids.ValueId) u32 {
        return @intCast(self.usesOf(val).len);
    }

    pub fn hasUses(self: *const UseDefAnalysis, val: ids.ValueId) bool {
        return self.useCount(val) > 0;
    }

    pub fn hasSingleUse(self: *const UseDefAnalysis, val: ids.ValueId) bool {
        return self.useCount(val) == 1;
    }

    pub fn compute(allocator: std.mem.Allocator, func: *const module_mod.Function) error{OutOfMemory}!UseDefAnalysis {
        const num_values: u32 = @intCast(func.values.items.len);
        const use_offsets = try allocator.alloc(u32, num_values + 1);
        errdefer allocator.free(use_offsets);
        @memset(use_offsets, 0);

        var total_uses: u32 = 0;
        const counts = try countUses(allocator, func, &total_uses);
        defer allocator.free(counts);

        const uses = try allocator.alloc(UseSite, total_uses);
        errdefer allocator.free(uses);

        var cursor: u32 = 0;
        for (0..num_values) |vi| {
            use_offsets[vi] = cursor;
            cursor += counts[vi];
            counts[vi] = use_offsets[vi]; // reuse as write cursor
        }
        use_offsets[num_values] = cursor;

        // Pass 2: populate CSR `uses` deterministically.
        for (func.block_order.items) |bid| {
            const blk = &func.blocks.items[bid.toIndex().?];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                if (!func.insts.items[iid.toIndex().?].alive) continue;

                if (func.instRichOperands(iid)) |rich| {
                    for (rich, 0..) |op, si| {
                        if (op == .value) {
                            recordUse(op.value, .{ .inst = iid, .kind = .rich_operand, .slot = @intCast(si) }, counts, uses, num_values);
                        }
                    }
                } else if (func.instOperands(iid)) |ops| {
                    for (ops, 0..) |v, si| {
                        recordUse(v, .{ .inst = iid, .kind = .inst_operand, .slot = @intCast(si) }, counts, uses, num_values);
                    }
                }

                switch (func.inst_extras.items[iid.toIndex().?]) {
                    .jump => |edge| recordEdgeArgs(func, edge, iid, .jump_edge_arg, 0, counts, uses, num_values),
                    .branch => |br| {
                        recordEdgeArgs(func, br.then_edge, iid, .branch_then_arg, 0, counts, uses, num_values);
                        recordEdgeArgs(func, br.else_edge, iid, .branch_else_arg, 0, counts, uses, num_values);
                    },
                    .switch_data => |sw| {
                        recordEdgeArgs(func, sw.default_edge, iid, .switch_default_arg, 0, counts, uses, num_values);
                        const cases = sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                        for (cases, 0..) |c, ci| {
                            recordEdgeArgs(func, c.edge, iid, .switch_case_arg, @intCast(ci), counts, uses, num_values);
                        }
                    },
                    else => {},
                }
            }
        }

        return .{
            .num_values = num_values,
            .use_offsets = use_offsets,
            .uses = uses,
        };
    }

    /// The number of uses of every value, for passes that need no use sites. Owned by the caller.
    pub fn countUses(allocator: std.mem.Allocator, func: *const module_mod.Function, total_uses: *u32) error{OutOfMemory}![]u32 {
        const num_values: u32 = @intCast(func.values.items.len);
        const counts = try allocator.alloc(u32, num_values);
        @memset(counts, 0);

        for (func.block_order.items) |bid| {
            const blk = &func.blocks.items[bid.toIndex().?];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                if (!func.insts.items[iid.toIndex().?].alive) continue;

                if (func.instRichOperands(iid)) |rich| {
                    for (rich) |op| {
                        if (op == .value) {
                            if (op.value.toIndex()) |vi| {
                                if (vi < num_values) {
                                    counts[vi] += 1;
                                    total_uses.* += 1;
                                }
                            }
                        }
                    }
                } else if (func.instOperands(iid)) |ops| {
                    for (ops) |v| {
                        if (v.toIndex()) |vi| {
                            if (vi < num_values) {
                                counts[vi] += 1;
                                total_uses.* += 1;
                            }
                        }
                    }
                }

                switch (func.inst_extras.items[iid.toIndex().?]) {
                    .jump => |edge| countEdgeArgs(func, edge, counts, total_uses, num_values),
                    .branch => |br| {
                        countEdgeArgs(func, br.then_edge, counts, total_uses, num_values);
                        countEdgeArgs(func, br.else_edge, counts, total_uses, num_values);
                    },
                    .switch_data => |sw| {
                        countEdgeArgs(func, sw.default_edge, counts, total_uses, num_values);
                        const cases = sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                        for (cases) |c| {
                            countEdgeArgs(func, c.edge, counts, total_uses, num_values);
                        }
                    },
                    else => {},
                }
            }
        }
        return counts;
    }

    fn countEdgeArgs(
        func: *const module_mod.Function,
        edge: module_mod.Edge,
        counts: []u32,
        total_uses: *u32,
        num_values: u32,
    ) void {
        const args = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
        for (args) |arg| {
            if (arg == .value) {
                if (arg.value.toIndex()) |vi| {
                    if (vi < num_values) {
                        counts[vi] += 1;
                        total_uses.* += 1;
                    }
                }
            }
        }
    }

    fn recordUse(
        val: ids.ValueId,
        site: UseSite,
        write_cursors: []u32,
        uses: []UseSite,
        num_values: u32,
    ) void {
        const vi = val.toIndex() orelse return;
        if (vi >= num_values) return;
        uses[write_cursors[vi]] = site;
        write_cursors[vi] += 1;
    }

    fn recordEdgeArgs(
        func: *const module_mod.Function,
        edge: module_mod.Edge,
        inst: ids.InstId,
        kind: UseKind,
        aux: u32,
        write_cursors: []u32,
        uses: []UseSite,
        num_values: u32,
    ) void {
        const args = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
        for (args, 0..) |arg, si| {
            if (arg == .value) {
                recordUse(arg.value, .{ .inst = inst, .kind = kind, .slot = @intCast(si), .aux = aux }, write_cursors, uses, num_values);
            }
        }
    }
};

/// Values that get another name, collected so that one sweep over the operand pools applies them all.
pub const Renames = struct {
    /// Indexed by value; empty until the first rename.
    to: []ids.ValueId = &.{},

    pub fn deinit(self: *Renames, allocator: std.mem.Allocator) void {
        allocator.free(self.to);
    }

    /// The current name of `v`: a new name may have been renamed itself.
    pub fn of(self: *Renames, v: ids.ValueId) ids.ValueId {
        var r = v;
        while (r.toIndex()) |i| {
            if (i >= self.to.len or ids.ValueId.eql(self.to[i], r)) break;
            const next = self.to[i];
            if (next.toIndex()) |n| if (n < self.to.len) {
                self.to[i] = self.to[n];
            };
            r = next;
        }
        return r;
    }

    pub fn put(self: *Renames, allocator: std.mem.Allocator, func: *const module_mod.Function, old_val: ids.ValueId, new_val: ids.ValueId) error{OutOfMemory}!void {
        if (self.to.len == 0) {
            self.to = try allocator.alloc(ids.ValueId, func.values.items.len);
            for (self.to, 0..) |*t, i| t.* = @fromBackingInt(@as(u32, @intCast(i)));
        }
        self.to[old_val.toIndex().?] = self.of(new_val);
    }

    /// `replaceAllUses` for all of them.
    pub fn apply(self: *Renames, func: *module_mod.Function) void {
        if (self.to.len == 0) return;
        for (func.operand_pool.items) |*v| v.* = self.of(v.*);
        for ([_][]module_mod.Operand{ func.rich_operand_pool.items, func.edge_arg_pool.items }) |pool| for (pool) |*op| {
            if (op.* == .value) op.value = self.of(op.value);
        };
    }
};

/// Rewrites every occurrence of `old_val` to `new_val` in `func`: the operand and edge argument
/// pools are swept from end to end, which is far cheaper than visiting the instructions. Operands of
/// dead instructions change too; nothing reads them. Returns the number of updated slots.
pub fn replaceAllUses(func: *module_mod.Function, old_val: ids.ValueId, new_val: ids.ValueId) u32 {
    if (ids.ValueId.eql(old_val, new_val)) return 0;
    var replaced: u32 = 0;
    for (func.operand_pool.items) |*v| {
        const hit = v.raw() == old_val.raw();
        v.* = if (hit) new_val else v.*;
        replaced += @intFromBool(hit);
    }
    for ([_][]module_mod.Operand{ func.rich_operand_pool.items, func.edge_arg_pool.items }) |pool| for (pool) |*op| {
        if (op.* == .value and ids.ValueId.eql(op.value, old_val)) {
            op.value = new_val;
            replaced += 1;
        }
    };
    return replaced;
}

test "use-def counts operands, rich edge args, and replaceAllUses preserves verification" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @ud_test
        \\func @f(%x: i64, %sel: i32) -> i64 {
        \\entry:
        \\    %c0 = add %x, 0
        \\    switch %sel, def(%c0), [0: c0(%c0), 1: c1(%c0)]
        \\c0(%a: i64):
        \\    ret %a
        \\c1(%b: i64):
        \\    %d = add %b, %c0
        \\    ret %d
        \\def(%z: i64):
        \\    ret %z
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const f = &mod.functions.items[0];
    const x_val = f.params.items[0];
    const c0_val = f.instResults(f.blocks.items[0].insts.items[0]).?[0];

    var ud = try UseDefAnalysis.compute(std.testing.allocator, f);
    defer ud.deinit(std.testing.allocator);

    try std.testing.expectEqual(@as(u32, 1), ud.useCount(x_val));
    try std.testing.expect(ud.hasSingleUse(x_val));
    // %c0 used in switch def + switch case 0 + switch case 1 + `add %b, %c0` = 4 uses!
    try std.testing.expectEqual(@as(u32, 4), ud.useCount(c0_val));

    const replaced = replaceAllUses(f, c0_val, x_val);
    try std.testing.expectEqual(@as(u32, 4), replaced);
    _ = mod.bumpRevision();
    try verifier.verify(&mod, &diags, .{});

    var ud2 = try UseDefAnalysis.compute(std.testing.allocator, f);
    defer ud2.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(u32, 0), ud2.useCount(c0_val));
    try std.testing.expectEqual(@as(u32, 5), ud2.useCount(x_val));
}
