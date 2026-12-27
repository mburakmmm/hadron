const std = @import("std");
const core_hash = @import("../core/hash.zig");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const use_def_mod = @import("use_def.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const effects_mod = @import("effects.zig");

const OpKey = struct {
    kind: u8, // 0=none, 1=value, 2=int_lit, 3=bool_lit, 4=f64_bits, 5=float_bits, 6=null_ptr, 7=constant of type b
    a: u64 = 0,
    b: u64 = 0,

    fn fromOperand(op: module_mod.Operand) ?OpKey {
        return switch (op) {
            .value => |v| .{ .kind = 1, .a = v.raw() },
            .literal => |lit| switch (lit) {
                .int => |iv| .{ .kind = 2, .a = @truncate(@as(u128, @bitCast(iv))), .b = @truncate(@as(u128, @bitCast(iv)) >> 64) },
                .boolean => |bv| .{ .kind = 3, .a = @intFromBool(bv) },
                .float_f64 => |fv| .{ .kind = 4, .a = @bitCast(fv) },
                .float_bits => |fb| .{ .kind = 5, .a = fb.bits, .b = fb.ty.raw() },
                .null_ptr => .{ .kind = 6 },
            },
        };
    }

    /// Like `fromOperand`; equal scalar constants have equal keys, whichever `const` defines them.
    fn ofValue(func: *const module_mod.Function, v: ids.ValueId) OpKey {
        const plain: OpKey = .{ .kind = 1, .a = v.raw() };
        const vd = func.values.items[v.toIndex() orelse return plain];
        if (vd.def != .inst_result) return plain;
        const iid = vd.def.inst_result.inst;
        if (opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) != .const_op) return plain;
        const rich = func.instRichOperands(iid) orelse return plain;
        if (rich.len != 1 or rich[0] != .literal) return plain;
        return switch (rich[0].literal) {
            .int => |x| .{ .kind = 7, .a = @bitCast(std.math.cast(i64, x) orelse return plain), .b = vd.ty.raw() },
            .float_f64 => |x| .{ .kind = 7, .a = @bitCast(x), .b = vd.ty.raw() },
            .float_bits => |x| .{ .kind = 7, .a = x.bits, .b = vd.ty.raw() },
            else => plain,
        };
    }

    fn lessThan(x: OpKey, y: OpKey) bool {
        if (x.kind != y.kind) return x.kind < y.kind;
        if (x.a != y.a) return x.a < y.a;
        return x.b < y.b;
    }
};

/// Whether both values are made by scalar `const` instructions of the same type and bits.
pub fn sameConstant(func: *const module_mod.Function, a: ids.ValueId, b: ids.ValueId) bool {
    const x = OpKey.ofValue(func, a);
    return x.kind == 7 and std.meta.eql(x, OpKey.ofValue(func, b));
}

const ExprKey = struct {
    opcode: u16,
    ty: u32,
    extra_tag: u8,
    extra_val: u32,
    op_count: u8,
    ops: [3]OpKey,

    fn hash(k: *const ExprKey) u64 {
        var h = core_hash.mix(@as(u64, k.opcode) | @as(u64, k.extra_tag) << 16 | @as(u64, k.op_count) << 24 | @as(u64, k.ty) << 32, k.extra_val);
        for (k.ops[0..k.op_count]) |o| h = core_hash.mix(core_hash.mix(h, @as(u64, o.kind) | @as(u64, o.b) << 32), o.a);
        return h;
    }

    fn eql(x: *const ExprKey, y: *const ExprKey) bool {
        if (x.opcode != y.opcode or x.ty != y.ty or x.extra_tag != y.extra_tag or x.extra_val != y.extra_val or x.op_count != y.op_count) return false;
        for (x.ops[0..x.op_count], y.ops[0..y.op_count]) |a, b| if (a.kind != b.kind or a.a != b.a or a.b != b.b) return false;
        return true;
    }
};

/// The expressions available on the way down the dominator tree. Entries of a hash form a chain with
/// the newest first, and entries leave in the reverse order they came in, so leaving a subtree only
/// moves chain heads back: nothing is searched or hashed again.
const Available = struct {
    heads: []u32,
    entries: std.ArrayList(Entry) = .empty,

    const none = std.math.maxInt(u32);
    const Entry = struct { hash: u32, prev: u32, val: ids.ValueId, key: ExprKey };

    fn init(allocator: std.mem.Allocator, n_insts: usize) error{OutOfMemory}!Available {
        const heads = try allocator.alloc(u32, std.math.ceilPowerOfTwo(usize, @max(16, n_insts)) catch return error.OutOfMemory);
        @memset(heads, none);
        return .{ .heads = heads };
    }

    fn deinit(self: *Available, allocator: std.mem.Allocator) void {
        allocator.free(self.heads);
        self.entries.deinit(allocator);
    }

    /// The value of an equal expression, or null after adding `val` for `key`.
    fn findOrAdd(self: *Available, allocator: std.mem.Allocator, key: *const ExprKey, val: ids.ValueId) error{OutOfMemory}!?ids.ValueId {
        const h: u32 = @truncate(key.hash());
        const head = &self.heads[h & (self.heads.len - 1)];
        var at = head.*;
        while (at != none) {
            const e = &self.entries.items[at];
            if (e.hash == h and e.key.eql(key)) return e.val;
            at = e.prev;
        }
        try self.entries.append(allocator, .{ .hash = h, .prev = head.*, .val = val, .key = key.* });
        head.* = @intCast(self.entries.items.len - 1);
        return null;
    }

    fn leave(self: *Available, mark: usize) void {
        while (self.entries.items.len > mark) {
            const e = self.entries.pop().?;
            self.heads[e.hash & (self.heads.len - 1)] = e.prev;
        }
    }
};

fn isCommutativeIntOp(op: opcodes.Opcode) bool {
    return switch (op) {
        .add, .mul, .bit_and, .bit_or, .bit_xor, .icmp_eq, .icmp_ne, .ptrcmp_eq, .ptrcmp_ne => true,
        else => false,
    };
}

/// Dominance-scoped Global Value Numbering (GVN) & Local CSE over pure single-result instructions.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) error{ InvalidFunction, OutOfMemory }!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or func.blocks.items.len == 0) return false;

    const cfg = try am.getCfg(mod, func_id);
    if (cfg.rpo.len == 0) return false;

    const num_blocks = func.blocks.items.len;
    const dom_children = try allocator.alloc(std.ArrayList(u32), num_blocks);
    defer {
        for (dom_children) |*dc| dc.deinit(allocator);
        allocator.free(dom_children);
    }
    @memset(dom_children, .empty);
    for (cfg.rpo[1..]) |b_idx| {
        try dom_children[cfg.idom[b_idx]].append(allocator, b_idx);
    }

    var table = try Available.init(allocator, func.insts.items.len);
    defer table.deinit(allocator);

    const Frame = struct {
        block: u32,
        child_idx: u32,
        mark: usize,
        entered: bool,
    };
    var stack: std.ArrayList(Frame) = .empty;
    defer stack.deinit(allocator);
    try stack.append(allocator, .{ .block = cfg.entry_block, .child_idx = 0, .mark = 0, .entered = false });

    var changed = false;
    while (stack.items.len > 0) {
        const top = &stack.items[stack.items.len - 1];
        if (!top.entered) {
            top.entered = true;
            top.mark = table.entries.items.len;

            const blk = &func.blocks.items[top.block];
            for (blk.insts.items) |iid| {
                if (!budget.consumeVisit(1)) break;
                const i_idx = iid.toIndex().?;
                const inst = func.insts.items[i_idx];
                if (!inst.alive) continue;
                const hop = opcodes.fromId(inst.opcode) orelse continue;
                if (hop == .const_op) continue;

                const eff = effects_mod.classifyInst(func, iid);
                if (!eff.isSafeToSpeculate()) continue; // strictly pure, non-alloc, non-trapping, non-memory!

                const results = func.instResults(iid) orelse continue;
                if (results.len != 1) continue;
                const res_val = results[0];

                var raw_ops: [3]OpKey = @splat(.{ .kind = 0 });
                var op_count: u8 = 0;
                var encodable = true;
                if (func.instRichOperands(iid)) |rich| {
                    if (rich.len > 3) continue;
                    op_count = @intCast(rich.len);
                    for (rich, 0..) |op, k| {
                        raw_ops[k] = (if (op == .value) OpKey.ofValue(func, op.value) else OpKey.fromOperand(op)) orelse {
                            encodable = false;
                            break;
                        };
                    }
                } else if (func.instOperands(iid)) |ops| {
                    if (ops.len > 3) continue;
                    op_count = @intCast(ops.len);
                    for (ops, 0..) |v, k| {
                        raw_ops[k] = OpKey.ofValue(func, v);
                    }
                } else continue;
                if (!encodable) continue;

                if (op_count == 2 and isCommutativeIntOp(hop)) {
                    if (OpKey.lessThan(raw_ops[1], raw_ops[0])) {
                        const tmp = raw_ops[0];
                        raw_ops[0] = raw_ops[1];
                        raw_ops[1] = tmp;
                    }
                }

                const extra = func.instExtra(iid) orelse .none;
                var extra_tag: u8 = 0;
                var extra_val: u32 = 0;
                switch (extra) {
                    .none => {},
                    .symbol => |sym| {
                        extra_tag = 1;
                        extra_val = sym.raw();
                    },
                    .field_index => |fi| {
                        extra_tag = 2;
                        extra_val = fi;
                    },
                    else => continue,
                }

                const key: ExprKey = .{
                    .opcode = inst.opcode,
                    .ty = inst.ty.raw(),
                    .extra_tag = extra_tag,
                    .extra_val = extra_val,
                    .op_count = op_count,
                    .ops = raw_ops,
                };

                if (try table.findOrAdd(allocator, &key, res_val)) |leader_val| {
                    if (budget.consumeRewrite(1)) {
                        _ = use_def_mod.replaceAllUses(func, res_val, leader_val);
                        func.insts.items[i_idx].alive = false;
                        changed = true;
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-GVN", .func = func_id, .kind = .applied, .reason = "eliminated dominated duplicate" });
                    }
                }
            }
        }

        const children = dom_children[top.block].items;
        if (top.child_idx < children.len) {
            const ch = children[top.child_idx];
            top.child_idx += 1;
            try stack.append(allocator, .{ .block = ch, .child_idx = 0, .mark = 0, .entered = false });
        } else {
            table.leave(top.mark);
            _ = stack.pop();
        }
    }

    if (changed) am.bumpKeepingCfg(mod, func_id);
    return changed;
}

test "GVN eliminates dominated commutative CSE while isolating sibling branches and trapping ops" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @gvn_test
        \\func @f(%a: i64, %b: i64, %cond: bool) -> i64 {
        \\entry:
        \\    %ab = add %a, %b
        \\    %q1 = sdiv %a, %b
        \\    branch %cond, left, right
        \\left:
        \\    %ba = add %b, %a
        \\    %loc_l = xor %a, 3
        \\    %t0 = add %ba, %loc_l
        \\    jump join(%t0)
        \\right:
        \\    %loc_r = xor %a, 3
        \\    %q2 = sdiv %a, %b
        \\    %t1 = add %loc_r, %q2
        \\    jump join(%t1)
        \\join(%v: i64):
        \\    %out = add %v, %q1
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

    var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);

    const changed = try run(std.testing.allocator, &am, &mod, @fromBackingInt(0), &budget, null);
    try std.testing.expect(changed);
    try verifier.verify(&mod, &diags, .{});

    const f = &mod.functions.items[0];
    // `%ba = add %b, %a` in `left` was eliminated by dominated `%ab = add %a, %b`.
    try std.testing.expect(!f.insts.items[f.blocks.items[1].insts.items[0].toIndex().?].alive);
    // `%loc_r = xor %a, 3` in `right` was NOT merged with sibling `%loc_l`!
    try std.testing.expect(f.insts.items[f.blocks.items[2].insts.items[0].toIndex().?].alive);
    // `%q2 = sdiv %a, %b` (may_trap) was NOT merged!
    try std.testing.expect(f.insts.items[f.blocks.items[2].insts.items[1].toIndex().?].alive);
}

test "P6.R11 GVN: equal constants are one value, so equal splats are too; other types and values are not" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%p: ptr, %x: vec<4, i32>) -> void {
        \\entry:
        \\    %a = const.i32 7
        \\    %b = const.i32 7
        \\    %c = const.i32 8
        \\    %va = splat.vec<4, i32> %a
        \\    %vb = splat.vec<4, i32> %b
        \\    %vc = splat.vec<4, i32> %c
        \\    %s = mul %x, %va
        \\    %t = add %s, %vb
        \\    %u = xor %t, %vc
        \\    store %p, %u [align(4)]
        \\    ret
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expect(try run(std.testing.allocator, &am, &mod, @fromBackingInt(0), &budget, null));
    var splats: u32 = 0;
    for (mod.functions.items[0].insts.items) |inst| {
        if (inst.alive and opcodes.fromId(inst.opcode) == .splat) splats += 1;
    }
    try std.testing.expectEqual(@as(u32, 2), splats);
}
