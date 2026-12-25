const std = @import("std");
const core_hash = @import("../core/hash.zig");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const value_mod = @import("../interp/value.zig");
const use_def_mod = @import("use_def.zig");
const budget_mod = @import("budget.zig");
const known_bits_mod = @import("known_bits.zig");

pub const EClassId = u32;
pub const invalid_eclass: EClassId = std.math.maxInt(EClassId);

pub const RewriteRuleId = enum {
    add_zero,
    sub_zero,
    sub_self,
    mul_zero,
    mul_one,
    mul_two,
    and_zero,
    and_all_ones,
    and_self,
    or_zero,
    or_all_ones,
    or_self,
    xor_zero,
    xor_all_ones_not,
    xor_self,
    not_not,
    neg_neg,
    add_sub_cancel,
    sub_add_cancel,
    xor_cancel,
    add_assoc_const,
    mul_assoc_const,
    and_assoc_const,
    or_assoc_const,
    xor_assoc_const,
    mul_distrib_add,
    de_morgan_and,
    de_morgan_or,
};

pub const ENodeKind = enum(u8) {
    opaque_val,
    const_int,
    add,
    sub,
    mul,
    bit_and,
    bit_or,
    bit_xor,
    bit_not,
    neg,

    pub fn isCommutative(self: ENodeKind) bool {
        return switch (self) {
            .add, .mul, .bit_and, .bit_or, .bit_xor => true,
            else => false,
        };
    }

    pub fn arity(self: ENodeKind) u8 {
        return switch (self) {
            .opaque_val, .const_int => 0,
            .bit_not, .neg => 1,
            .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => 2,
        };
    }

    pub fn cost(self: ENodeKind) u32 {
        return switch (self) {
            .opaque_val => 0,
            .const_int => 1,
            .add, .sub, .bit_and, .bit_or, .bit_xor, .bit_not, .neg => 2,
            .mul => 6,
        };
    }

    pub fn toOpcode(self: ENodeKind) ?opcodes.Opcode {
        return switch (self) {
            .opaque_val => null,
            .const_int => .const_op,
            .add => .add,
            .sub => .sub,
            .mul => .mul,
            .bit_and => .bit_and,
            .bit_or => .bit_or,
            .bit_xor => .bit_xor,
            .bit_not => .bit_not,
            .neg => .neg,
        };
    }
};

/// The generic hash feeds a node field by field; three multiplications mix one just as well.
const ENodeContext = struct {
    pub fn hash(_: ENodeContext, n: ENode) u64 {
        const head = @as(u64, @backingInt(n.kind)) | @as(u64, n.width) << 8 | @as(u64, n.ty_raw) << 16;
        const edges = @as(u64, n.a) | @as(u64, n.b) << 32;
        return core_hash.mix(core_hash.mix(core_hash.mix(0, head), edges), n.payload);
    }
    pub fn eql(_: ENodeContext, x: ENode, y: ENode) bool {
        return x.payload == y.payload and x.a == y.a and x.b == y.b and x.kind == y.kind and x.width == y.width and x.ty_raw == y.ty_raw;
    }
};

const ENodeMap = std.HashMap(ENode, EClassId, ENodeContext, std.hash_map.default_max_load_percentage);

pub const ENode = struct {
    kind: ENodeKind,
    width: u8,
    ty_raw: u32,
    payload: u64 = 0,
    a: EClassId = invalid_eclass,
    b: EClassId = invalid_eclass,

    pub fn canonical(self: ENode, parents: []const EClassId) ENode {
        var out = self;
        if (out.kind.arity() >= 1 and out.a != invalid_eclass) {
            out.a = findRootConst(parents, out.a);
        }
        if (out.kind.arity() == 2 and out.b != invalid_eclass) {
            out.b = findRootConst(parents, out.b);
            if (out.kind.isCommutative() and out.a > out.b) {
                std.mem.swap(EClassId, &out.a, &out.b);
            }
        }
        if (out.kind == .const_int) {
            out.payload &= known_bits_mod.widthMask(out.width);
        }
        return out;
    }

    pub fn eql(x: ENode, y: ENode) bool {
        return x.kind == y.kind and
            x.width == y.width and
            x.ty_raw == y.ty_raw and
            x.payload == y.payload and
            x.a == y.a and
            x.b == y.b;
    }
};

pub const EGraphLimits = struct {
    max_enodes: u32 = 1024,
    max_eclasses: u32 = 512,
    max_iterations: u32 = 4,
};

fn findRootConst(parents: []const EClassId, start: EClassId) EClassId {
    var cur = start;
    while (parents[cur] != cur) {
        cur = parents[cur];
    }
    return cur;
}

const PendingRewrite = union(enum) {
    merge_classes: struct { a: EClassId, b: EClassId },
    add_node_to_class: struct { target: EClassId, node: ENode },
    add_const_and_binop: struct { target: EClassId, kind: ENodeKind, lhs: EClassId, const_val: u64, ty_raw: u32, width: u8 },
    add_unary_of_binop: struct { target: EClassId, unary: ENodeKind, binop: ENodeKind, x: EClassId, y: EClassId, ty_raw: u32, width: u8 },
};

pub const ExtractionTable = struct {
    best_cost: []u32,
    best_node: []?ENode,

    pub fn deinit(self: *ExtractionTable, allocator: std.mem.Allocator) void {
        allocator.free(self.best_cost);
        allocator.free(self.best_node);
    }
};

/// Bounded deterministic e-graph for proven pure bitvector expressions (zero CFG/memory/trap merging).
pub const EGraph = struct {
    allocator: std.mem.Allocator,
    parents: std.ArrayList(EClassId) = .empty,
    classes: std.ArrayList(std.ArrayList(ENode)) = .empty,
    hashcons: ENodeMap,
    total_enodes: u32 = 0,

    pub fn init(allocator: std.mem.Allocator) EGraph {
        return .{
            .allocator = allocator,
            .hashcons = ENodeMap.init(allocator),
        };
    }

    pub fn deinit(self: *EGraph) void {
        for (self.classes.items) |*list| list.deinit(self.allocator);
        self.classes.deinit(self.allocator);
        self.parents.deinit(self.allocator);
        self.hashcons.deinit();
    }

    pub fn find(self: *EGraph, start: EClassId) EClassId {
        var cur = start;
        while (self.parents.items[cur] != cur) {
            self.parents.items[cur] = self.parents.items[self.parents.items[cur]];
            cur = self.parents.items[cur];
        }
        return cur;
    }

    pub fn add(self: *EGraph, limits: EGraphLimits, raw_node: ENode) error{OutOfMemory}!?EClassId {
        const node = raw_node.canonical(self.parents.items);
        if (self.hashcons.get(node)) |existing| {
            return self.find(existing);
        }
        if (self.parents.items.len >= limits.max_eclasses or self.total_enodes >= limits.max_enodes) {
            return null;
        }
        const cid: EClassId = @intCast(self.parents.items.len);
        try self.parents.append(self.allocator, cid);
        var list: std.ArrayList(ENode) = .empty;
        errdefer list.deinit(self.allocator);
        try list.append(self.allocator, node);
        try self.classes.append(self.allocator, list);
        try self.hashcons.put(node, cid);
        self.total_enodes += 1;
        return cid;
    }

    pub fn merge(self: *EGraph, a: EClassId, b: EClassId) error{OutOfMemory}!EClassId {
        const ra = self.find(a);
        const rb = self.find(b);
        if (ra == rb) return ra;

        // Deterministic canonical winner: always union larger ID into smaller ID.
        const lo = @min(ra, rb);
        const hi = @max(ra, rb);
        self.parents.items[hi] = lo;

        if (self.classes.items[hi].items.len > 0) {
            try self.classes.items[lo].appendSlice(self.allocator, self.classes.items[hi].items);
            self.classes.items[hi].clearAndFree(self.allocator);
        }
        return lo;
    }

    pub fn rebuild(self: *EGraph) error{OutOfMemory}!void {
        const Pair = struct { a: EClassId, b: EClassId };
        var pending: std.ArrayList(Pair) = .empty;
        defer pending.deinit(self.allocator);

        var dedup: std.ArrayList(ENode) = .empty;
        defer dedup.deinit(self.allocator);

        while (true) {
            pending.clearRetainingCapacity();
            self.hashcons.clearRetainingCapacity();

            for (0..self.classes.items.len) |raw_cid| {
                const cid: EClassId = @intCast(raw_cid);
                if (self.find(cid) != cid) continue;

                dedup.clearRetainingCapacity();
                const list = &self.classes.items[cid];
                for (list.items) |raw_n| {
                    const cn = raw_n.canonical(self.parents.items);
                    var seen = false;
                    for (dedup.items) |prev| {
                        if (ENode.eql(prev, cn)) {
                            seen = true;
                            break;
                        }
                    }
                    if (!seen) try dedup.append(self.allocator, cn);
                }

                list.clearRetainingCapacity();
                try list.appendSlice(self.allocator, dedup.items);

                for (list.items) |cn| {
                    const gop = try self.hashcons.getOrPut(cn);
                    if (!gop.found_existing) {
                        gop.value_ptr.* = cid;
                    } else if (self.find(gop.value_ptr.*) != cid) {
                        try pending.append(self.allocator, .{ .a = cid, .b = self.find(gop.value_ptr.*) });
                    }
                }
            }

            if (pending.items.len == 0) break;
            for (pending.items) |p| {
                _ = try self.merge(p.a, p.b);
            }
        }
    }

    fn classConst(self: *EGraph, cid: EClassId) ?u64 {
        const root = self.find(cid);
        for (self.classes.items[root].items) |n| {
            if (n.kind == .const_int) return n.payload;
        }
        return null;
    }

    fn evalPureBinop(kind: ENodeKind, width: u8, lhs: u64, rhs: u64) u64 {
        const m = known_bits_mod.widthMask(width);
        const a = lhs & m;
        const b = rhs & m;
        return (switch (kind) {
            .add => a +% b,
            .sub => a -% b,
            .mul => a *% b,
            .bit_and => a & b,
            .bit_or => a | b,
            .bit_xor => a ^ b,
            else => unreachable,
        }) & m;
    }

    fn evalPureUnop(kind: ENodeKind, width: u8, x: u64) u64 {
        const m = known_bits_mod.widthMask(width);
        const a = x & m;
        return (switch (kind) {
            .bit_not => ~a,
            .neg => (~a) +% 1,
            else => unreachable,
        }) & m;
    }

    pub fn saturate(self: *EGraph, limits: EGraphLimits, budget: *budget_mod.WorkBudget) error{OutOfMemory}!u32 {
        var rewrites: std.ArrayList(PendingRewrite) = .empty;
        defer rewrites.deinit(self.allocator);

        var applied_total: u32 = 0;
        var iter: u32 = 0;
        while (iter < limits.max_iterations and !budget.exhausted) : (iter += 1) {
            rewrites.clearRetainingCapacity();

            for (0..self.classes.items.len) |raw_cid| {
                const cid: EClassId = @intCast(raw_cid);
                if (self.find(cid) != cid) continue;

                for (self.classes.items[cid].items) |raw_n| {
                    if (!budget.consumeAnalysisStep(1)) break;
                    const n = raw_n.canonical(self.parents.items);
                    const w = n.width;
                    const m = known_bits_mod.widthMask(w);

                    switch (n.kind) {
                        .opaque_val, .const_int => {},
                        .bit_not, .neg => {
                            const child = self.find(n.a);
                            if (self.classConst(child)) |cv| {
                                try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                    .target = cid,
                                    .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = evalPureUnop(n.kind, w, cv) },
                                } });
                            }
                            // Double-unary involutions: ~~x => x, --x => x
                            for (self.classes.items[child].items) |cn| {
                                if (cn.kind == n.kind) {
                                    try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(cn.a) } });
                                }
                            }
                        },
                        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
                            const lhs = self.find(n.a);
                            const rhs = self.find(n.b);
                            const lc = self.classConst(lhs);
                            const rc = self.classConst(rhs);

                            // Constant fold
                            if (lc != null and rc != null) {
                                try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                    .target = cid,
                                    .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = evalPureBinop(n.kind, w, lc.?, rc.?) },
                                } });
                            }

                            switch (n.kind) {
                                .add => {
                                    if (lc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = rhs } });
                                    if (rc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });

                                    // (x - y) + y => x  (check both orientations since add is commutative)
                                    for (self.classes.items[lhs].items) |ln| {
                                        if (ln.kind == .sub and self.find(ln.b) == rhs) {
                                            try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(ln.a) } });
                                        }
                                        // (x + c1) + c2 => x + (c1 + c2)
                                        if (rc != null and ln.kind == .add) {
                                            if (self.classConst(ln.b)) |c1| {
                                                try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                    .target = cid,
                                                    .kind = .add,
                                                    .lhs = self.find(ln.a),
                                                    .const_val = (c1 +% rc.?) & m,
                                                    .ty_raw = n.ty_raw,
                                                    .width = w,
                                                } });
                                            }
                                            if (self.classConst(ln.a)) |c1| {
                                                try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                    .target = cid,
                                                    .kind = .add,
                                                    .lhs = self.find(ln.b),
                                                    .const_val = (c1 +% rc.?) & m,
                                                    .ty_raw = n.ty_raw,
                                                    .width = w,
                                                } });
                                            }
                                        }
                                    }
                                    for (self.classes.items[rhs].items) |rn| {
                                        if (rn.kind == .sub and self.find(rn.b) == lhs) {
                                            try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(rn.a) } });
                                        }
                                        if (lc != null and rn.kind == .add) {
                                            if (self.classConst(rn.b)) |c1| {
                                                try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                    .target = cid,
                                                    .kind = .add,
                                                    .lhs = self.find(rn.a),
                                                    .const_val = (c1 +% lc.?) & m,
                                                    .ty_raw = n.ty_raw,
                                                    .width = w,
                                                } });
                                            }
                                            if (self.classConst(rn.a)) |c1| {
                                                try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                    .target = cid,
                                                    .kind = .add,
                                                    .lhs = self.find(rn.b),
                                                    .const_val = (c1 +% lc.?) & m,
                                                    .ty_raw = n.ty_raw,
                                                    .width = w,
                                                } });
                                            }
                                        }
                                    }

                                    // (x * c1) + (x * c2) => x * (c1 + c2)
                                    for (self.classes.items[lhs].items) |ln| {
                                        if (ln.kind != .mul) continue;
                                        for (self.classes.items[rhs].items) |rn| {
                                            if (rn.kind != .mul) continue;
                                            const la = self.find(ln.a);
                                            const lb = self.find(ln.b);
                                            const ra = self.find(rn.a);
                                            const rb = self.find(rn.b);
                                            const pairs = [_]struct { x1: EClassId, y1: EClassId, x2: EClassId, y2: EClassId }{
                                                .{ .x1 = la, .y1 = lb, .x2 = ra, .y2 = rb },
                                                .{ .x1 = la, .y1 = lb, .x2 = rb, .y2 = ra },
                                                .{ .x1 = lb, .y1 = la, .x2 = ra, .y2 = rb },
                                                .{ .x1 = lb, .y1 = la, .x2 = rb, .y2 = ra },
                                            };
                                            for (pairs) |pr| {
                                                if (pr.x1 == pr.x2) {
                                                    if (self.classConst(pr.y1)) |c1| {
                                                        if (self.classConst(pr.y2)) |c2| {
                                                            try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                                .target = cid,
                                                                .kind = .mul,
                                                                .lhs = pr.x1,
                                                                .const_val = (c1 +% c2) & m,
                                                                .ty_raw = n.ty_raw,
                                                                .width = w,
                                                            } });
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                },
                                .sub => {
                                    if (rc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });
                                    if (lhs == rhs) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = 0 },
                                        } });
                                    }
                                    // (x + y) - y => x
                                    for (self.classes.items[lhs].items) |ln| {
                                        if (ln.kind == .add) {
                                            if (self.find(ln.b) == rhs) {
                                                try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(ln.a) } });
                                            }
                                            if (self.find(ln.a) == rhs) {
                                                try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(ln.b) } });
                                            }
                                        }
                                    }
                                },
                                .mul => {
                                    if (lc == 0 or rc == 0) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = 0 },
                                        } });
                                    }
                                    if (lc == 1) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = rhs } });
                                    if (rc == 1) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });
                                    if (lc == 2) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .add, .width = w, .ty_raw = n.ty_raw, .a = rhs, .b = rhs },
                                        } });
                                    }
                                    if (rc == 2) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .add, .width = w, .ty_raw = n.ty_raw, .a = lhs, .b = lhs },
                                        } });
                                    }
                                    // (x * c1) * c2 => x * (c1 * c2)
                                    if (rc != null) {
                                        for (self.classes.items[lhs].items) |ln| {
                                            if (ln.kind == .mul) {
                                                if (self.classConst(ln.b)) |c1| {
                                                    try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                        .target = cid,
                                                        .kind = .mul,
                                                        .lhs = self.find(ln.a),
                                                        .const_val = (c1 *% rc.?) & m,
                                                        .ty_raw = n.ty_raw,
                                                        .width = w,
                                                    } });
                                                }
                                            }
                                        }
                                    }
                                    if (lc != null) {
                                        for (self.classes.items[rhs].items) |rn| {
                                            if (rn.kind == .mul) {
                                                if (self.classConst(rn.b)) |c1| {
                                                    try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                        .target = cid,
                                                        .kind = .mul,
                                                        .lhs = self.find(rn.a),
                                                        .const_val = (c1 *% lc.?) & m,
                                                        .ty_raw = n.ty_raw,
                                                        .width = w,
                                                    } });
                                                }
                                            }
                                        }
                                    }
                                },
                                .bit_and => {
                                    if (lc == 0 or rc == 0) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = 0 },
                                        } });
                                    }
                                    if (lc != null and lc.? == m) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = rhs } });
                                    if (rc != null and rc.? == m) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });
                                    if (lhs == rhs) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });

                                    // (x & c1) & c2 => x & (c1 & c2)
                                    if (rc != null) {
                                        for (self.classes.items[lhs].items) |ln| {
                                            if (ln.kind == .bit_and) {
                                                if (self.classConst(ln.b)) |c1| {
                                                    try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                        .target = cid,
                                                        .kind = .bit_and,
                                                        .lhs = self.find(ln.a),
                                                        .const_val = c1 & rc.?,
                                                        .ty_raw = n.ty_raw,
                                                        .width = w,
                                                    } });
                                                }
                                            }
                                        }
                                    }
                                    // De Morgan: (~x) & (~y) => ~(x | y)
                                    for (self.classes.items[lhs].items) |ln| {
                                        if (ln.kind != .bit_not) continue;
                                        for (self.classes.items[rhs].items) |rn| {
                                            if (rn.kind != .bit_not) continue;
                                            try rewrites.append(self.allocator, .{ .add_unary_of_binop = .{
                                                .target = cid,
                                                .unary = .bit_not,
                                                .binop = .bit_or,
                                                .x = self.find(ln.a),
                                                .y = self.find(rn.a),
                                                .ty_raw = n.ty_raw,
                                                .width = w,
                                            } });
                                        }
                                    }
                                },
                                .bit_or => {
                                    if (lc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = rhs } });
                                    if (rc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });
                                    if ((lc != null and lc.? == m) or (rc != null and rc.? == m)) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = m },
                                        } });
                                    }
                                    if (lhs == rhs) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });

                                    // (x | c1) | c2 => x | (c1 | c2)
                                    if (rc != null) {
                                        for (self.classes.items[lhs].items) |ln| {
                                            if (ln.kind == .bit_or) {
                                                if (self.classConst(ln.b)) |c1| {
                                                    try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                        .target = cid,
                                                        .kind = .bit_or,
                                                        .lhs = self.find(ln.a),
                                                        .const_val = c1 | rc.?,
                                                        .ty_raw = n.ty_raw,
                                                        .width = w,
                                                    } });
                                                }
                                            }
                                        }
                                    }
                                    // De Morgan: (~x) | (~y) => ~(x & y)
                                    for (self.classes.items[lhs].items) |ln| {
                                        if (ln.kind != .bit_not) continue;
                                        for (self.classes.items[rhs].items) |rn| {
                                            if (rn.kind != .bit_not) continue;
                                            try rewrites.append(self.allocator, .{ .add_unary_of_binop = .{
                                                .target = cid,
                                                .unary = .bit_not,
                                                .binop = .bit_and,
                                                .x = self.find(ln.a),
                                                .y = self.find(rn.a),
                                                .ty_raw = n.ty_raw,
                                                .width = w,
                                            } });
                                        }
                                    }
                                },
                                .bit_xor => {
                                    if (lc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = rhs } });
                                    if (rc == 0) try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = lhs } });
                                    if (lc != null and lc.? == m) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .bit_not, .width = w, .ty_raw = n.ty_raw, .a = rhs },
                                        } });
                                    }
                                    if (rc != null and rc.? == m) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .bit_not, .width = w, .ty_raw = n.ty_raw, .a = lhs },
                                        } });
                                    }
                                    if (lhs == rhs) {
                                        try rewrites.append(self.allocator, .{ .add_node_to_class = .{
                                            .target = cid,
                                            .node = .{ .kind = .const_int, .width = w, .ty_raw = n.ty_raw, .payload = 0 },
                                        } });
                                    }
                                    // (x ^ y) ^ y => x & (x ^ c1) ^ c2 => x ^ (c1 ^ c2)
                                    for (self.classes.items[lhs].items) |ln| {
                                        if (ln.kind == .bit_xor) {
                                            if (self.find(ln.b) == rhs) {
                                                try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(ln.a) } });
                                            }
                                            if (self.find(ln.a) == rhs) {
                                                try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(ln.b) } });
                                            }
                                            if (rc != null) {
                                                if (self.classConst(ln.b)) |c1| {
                                                    try rewrites.append(self.allocator, .{ .add_const_and_binop = .{
                                                        .target = cid,
                                                        .kind = .bit_xor,
                                                        .lhs = self.find(ln.a),
                                                        .const_val = c1 ^ rc.?,
                                                        .ty_raw = n.ty_raw,
                                                        .width = w,
                                                    } });
                                                }
                                            }
                                        }
                                    }
                                    for (self.classes.items[rhs].items) |rn| {
                                        if (rn.kind == .bit_xor) {
                                            if (self.find(rn.b) == lhs) {
                                                try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(rn.a) } });
                                            }
                                            if (self.find(rn.a) == lhs) {
                                                try rewrites.append(self.allocator, .{ .merge_classes = .{ .a = cid, .b = self.find(rn.b) } });
                                            }
                                        }
                                    }
                                },
                                else => {},
                            }
                        },
                    }
                }
            }

            if (rewrites.items.len == 0) break;

            var iter_changed = false;
            for (rewrites.items) |rw| {
                switch (rw) {
                    .merge_classes => |mc| {
                        if (self.find(mc.a) != self.find(mc.b)) {
                            _ = try self.merge(mc.a, mc.b);
                            iter_changed = true;
                        }
                    },
                    .add_node_to_class => |an| {
                        const existing_root = self.find(an.target);
                        if (try self.add(limits, an.node)) |new_cid| {
                            if (self.find(new_cid) != existing_root) {
                                _ = try self.merge(existing_root, new_cid);
                                iter_changed = true;
                            }
                        }
                    },
                    .add_const_and_binop => |cb| {
                        const existing_root = self.find(cb.target);
                        const c_node: ENode = .{ .kind = .const_int, .width = cb.width, .ty_raw = cb.ty_raw, .payload = cb.const_val };
                        if (try self.add(limits, c_node)) |c_cid| {
                            const b_node: ENode = .{ .kind = cb.kind, .width = cb.width, .ty_raw = cb.ty_raw, .a = self.find(cb.lhs), .b = c_cid };
                            if (try self.add(limits, b_node)) |b_cid| {
                                if (self.find(b_cid) != existing_root) {
                                    _ = try self.merge(existing_root, b_cid);
                                    iter_changed = true;
                                }
                            }
                        }
                    },
                    .add_unary_of_binop => |ub| {
                        const existing_root = self.find(ub.target);
                        const b_node: ENode = .{ .kind = ub.binop, .width = ub.width, .ty_raw = ub.ty_raw, .a = self.find(ub.x), .b = self.find(ub.y) };
                        if (try self.add(limits, b_node)) |b_cid| {
                            const u_node: ENode = .{ .kind = ub.unary, .width = ub.width, .ty_raw = ub.ty_raw, .a = b_cid };
                            if (try self.add(limits, u_node)) |u_cid| {
                                if (self.find(u_cid) != existing_root) {
                                    _ = try self.merge(existing_root, u_cid);
                                    iter_changed = true;
                                }
                            }
                        }
                    },
                }
            }

            try self.rebuild();
            if (!iter_changed) break;
            applied_total += 1;
        }

        return applied_total;
    }

    fn nodeLessThan(a_cost: u32, a: ENode, b_cost: u32, b: ENode) bool {
        if (a_cost != b_cost) return a_cost < b_cost;
        if (a.kind.arity() != b.kind.arity()) return a.kind.arity() < b.kind.arity();
        if (@backingInt(a.kind) != @backingInt(b.kind)) return @backingInt(a.kind) < @backingInt(b.kind);
        if (a.a != b.a) return a.a < b.a;
        if (a.b != b.b) return a.b < b.b;
        return a.payload < b.payload;
    }

    /// Bottom-up strictly acyclic deterministic extraction weighted by node cost.
    pub fn extractAll(self: *EGraph, allocator: std.mem.Allocator) error{OutOfMemory}!ExtractionTable {
        const n_classes = self.parents.items.len;
        const inf_cost: u32 = std.math.maxInt(u32);
        const best_cost = try allocator.alloc(u32, n_classes);
        errdefer allocator.free(best_cost);
        @memset(best_cost, inf_cost);

        const best_node = try allocator.alloc(?ENode, n_classes);
        errdefer allocator.free(best_node);
        @memset(best_node, null);

        var changed = true;
        var pass: usize = 0;
        while (changed and pass <= n_classes) : (pass += 1) {
            changed = false;
            for (0..n_classes) |raw_cid| {
                const cid: EClassId = @intCast(raw_cid);
                if (self.find(cid) != cid) continue;

                for (self.classes.items[cid].items) |raw_n| {
                    const cn = raw_n.canonical(self.parents.items);
                    const ar = cn.kind.arity();
                    var child_cost: u32 = 0;
                    if (ar >= 1) {
                        const ca = best_cost[cn.a];
                        if (ca == inf_cost) continue;
                        child_cost +|= ca;
                    }
                    if (ar == 2) {
                        const cb = best_cost[cn.b];
                        if (cb == inf_cost) continue;
                        child_cost +|= cb;
                    }
                    const total = child_cost +| cn.kind.cost();
                    if (best_node[cid] == null or nodeLessThan(total, cn, best_cost[cid], best_node[cid].?)) {
                        if (best_node[cid] == null or total != best_cost[cid] or !ENode.eql(best_node[cid].?, cn)) {
                            best_cost[cid] = total;
                            best_node[cid] = cn;
                            changed = true;
                        }
                    }
                }
            }
        }

        return .{ .best_cost = best_cost, .best_node = best_node };
    }
};

fn opcodeToENodeKind(hop: opcodes.Opcode) ?ENodeKind {
    return switch (hop) {
        .const_op => .const_int,
        .add => .add,
        .sub => .sub,
        .mul => .mul,
        .bit_and => .bit_and,
        .bit_or => .bit_or,
        .bit_xor => .bit_xor,
        .bit_not => .bit_not,
        .neg => .neg,
        else => null,
    };
}

fn materializeEClass(
    allocator: std.mem.Allocator,
    eg: *EGraph,
    ext: *const ExtractionTable,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    blk_id: ids.BlockId,
    insert_pos: *usize,
    cid_raw: EClassId,
    live_class_val: []ids.ValueId,
    target: target_mod.Target,
) module_mod.ModuleError!?ids.ValueId {
    const cid = eg.find(cid_raw);
    if (live_class_val[cid].isValid()) return live_class_val[cid];

    const bn = ext.best_node[cid] orelse return null;
    switch (bn.kind) {
        .opaque_val => {
            const vid: ids.ValueId = @fromBackingInt(@intCast(bn.payload));
            live_class_val[cid] = vid;
            return vid;
        },
        .const_int => {
            const ty_id: ids.TypeId = @fromBackingInt(bn.ty_raw);
            const c_inst = try func.appendRichInst(
                allocator,
                blk_id,
                opcodes.info(.const_op).id,
                ty_id,
                &.{.{ .literal = .{ .int = @as(i128, bn.payload) } }},
                &.{ty_id},
                &.{},
                .none,
                func.span,
                false,
                &mod.types,
                mod.ctx.limits,
            );
            // Move newly appended instruction from end of block to `insert_pos`.
            const blk_insts = &func.blocks.items[blk_id.toIndex().?].insts;
            const appended = blk_insts.pop().?;
            try blk_insts.insert(allocator, insert_pos.*, appended);
            insert_pos.* += 1;

            const rv = func.instResults(c_inst).?[0];
            live_class_val[cid] = rv;
            return rv;
        },
        .bit_not, .neg => {
            const va = try materializeEClass(allocator, eg, ext, mod, func, blk_id, insert_pos, bn.a, live_class_val, target) orelse return null;
            const ty_id: ids.TypeId = @fromBackingInt(bn.ty_raw);
            const hop = bn.kind.toOpcode().?;
            const n_inst = try func.appendRichInst(
                allocator,
                blk_id,
                opcodes.info(hop).id,
                ty_id,
                &.{.{ .value = va }},
                &.{ty_id},
                &.{},
                .none,
                func.span,
                false,
                &mod.types,
                mod.ctx.limits,
            );
            const blk_insts = &func.blocks.items[blk_id.toIndex().?].insts;
            const appended = blk_insts.pop().?;
            try blk_insts.insert(allocator, insert_pos.*, appended);
            insert_pos.* += 1;

            const rv = func.instResults(n_inst).?[0];
            live_class_val[cid] = rv;
            return rv;
        },
        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
            const va = try materializeEClass(allocator, eg, ext, mod, func, blk_id, insert_pos, bn.a, live_class_val, target) orelse return null;
            const vb = try materializeEClass(allocator, eg, ext, mod, func, blk_id, insert_pos, bn.b, live_class_val, target) orelse return null;
            const ty_id: ids.TypeId = @fromBackingInt(bn.ty_raw);
            const hop = bn.kind.toOpcode().?;
            const n_inst = try func.appendRichInst(
                allocator,
                blk_id,
                opcodes.info(hop).id,
                ty_id,
                &.{ .{ .value = va }, .{ .value = vb } },
                &.{ty_id},
                &.{},
                .none,
                func.span,
                false,
                &mod.types,
                mod.ctx.limits,
            );
            const blk_insts = &func.blocks.items[blk_id.toIndex().?].insts;
            const appended = blk_insts.pop().?;
            try blk_insts.insert(allocator, insert_pos.*, appended);
            insert_pos.* += 1;

            const rv = func.instResults(n_inst).?[0];
            live_class_val[cid] = rv;
            return rv;
        },
    }
}

/// Runs bounded per-block e-graph rewriting over pure acyclic integer DAGs (never crossing CFG,
/// memory, traps, volatiles, or floating-point semantics).
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    limits: EGraphLimits,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or budget.exhausted) return false;

    // Rewrites materialize new values/instructions and `replaceAllUses` redirects uses in later
    // blocks to them, so both tables are regrown per block to the function's current size.
    var val_to_class = try allocator.alloc(EClassId, func.values.items.len);
    defer allocator.free(val_to_class);
    var orig_cost = try allocator.alloc(u32, func.insts.items.len);
    defer allocator.free(orig_cost);

    var any_changed = false;

    for (func.block_order.items) |bid| {
        if (budget.exhausted) break;
        const b_idx = bid.toIndex().?;
        const blk = &func.blocks.items[b_idx];
        if (!blk.alive or blk.insts.items.len == 0) continue;

        if (val_to_class.len < func.values.items.len) val_to_class = try allocator.realloc(val_to_class, func.values.items.len);
        if (orig_cost.len < func.insts.items.len) orig_cost = try allocator.realloc(orig_cost, func.insts.items.len);
        @memset(val_to_class, invalid_eclass);
        @memset(orig_cost, 0);

        var eg = EGraph.init(allocator);
        defer eg.deinit();

        const pbits = target.pointer_bits;

        const EnsureLeaf = struct {
            fn getOrAdd(
                g: *EGraph,
                m: *const module_mod.Module,
                f: *const module_mod.Function,
                lim: EGraphLimits,
                vmap: []EClassId,
                op: module_mod.Operand,
                expected_ty: ids.TypeId,
                pb: u16,
            ) error{OutOfMemory}!?EClassId {
                _ = f;
                const w = known_bits_mod.bitWidthForType(m, expected_ty, pb) orelse return null;
                switch (op) {
                    .value => |v| {
                        const vi = v.toIndex().?;
                        if (vmap[vi] != invalid_eclass) return g.find(vmap[vi]);
                        const cid = try g.add(lim, .{
                            .kind = .opaque_val,
                            .width = w,
                            .ty_raw = expected_ty.raw(),
                            .payload = v.raw(),
                        }) orelse return null;
                        vmap[vi] = cid;
                        return cid;
                    },
                    .literal => |lit| {
                        const rv = value_mod.fromLiteralForTarget(lit, expected_ty, &m.types, pb) catch return null;
                        const bits: u64 = switch (rv) {
                            .i8_val => |x| x,
                            .i16_val => |x| x,
                            .i32_val => |x| x,
                            .i64_val => |x| x,
                            .isize_val => |x| x,
                            else => return null,
                        };
                        return try g.add(lim, .{
                            .kind = .const_int,
                            .width = w,
                            .ty_raw = expected_ty.raw(),
                            .payload = bits & known_bits_mod.widthMask(w),
                        });
                    },
                }
            }
        }.getOrAdd;

        // 1. Populate pure integer DAG nodes inside `blk` in execution order.
        const val_orig_cost = try allocator.alloc(u32, func.values.items.len);
        defer allocator.free(val_orig_cost);
        @memset(val_orig_cost, 0);

        for (blk.insts.items) |iid| {
            const i_idx = iid.toIndex().?;
            const inst = func.insts.items[i_idx];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode) orelse continue;
            const kind = opcodeToENodeKind(hop) orelse continue;
            const res = func.instResults(iid) orelse continue;
            if (res.len != 1) continue;
            const r_val = res[0];
            const r_vi = r_val.toIndex().?;
            const r_ty = func.values.items[r_vi].ty;
            const w = known_bits_mod.bitWidthForType(mod, r_ty, pbits) orelse continue;
            if (w < 8) continue; // skip 1-bit bool; pure e-graph targets integer i8..i64/isize

            var scratch: [2]module_mod.Operand = undefined;
            const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich|
                rich
            else blk_ops: {
                const v_ops = func.instOperands(iid) orelse continue;
                if (v_ops.len > scratch.len) continue;
                for (v_ops, 0..) |v, k| scratch[k] = .{ .value = v };
                break :blk_ops scratch[0..v_ops.len];
            };

            switch (kind) {
                .const_int => {
                    if (ops.len != 1) continue;
                    const c_cid = try EnsureLeaf(&eg, mod, func, limits, val_to_class, ops[0], r_ty, pbits) orelse continue;
                    val_to_class[r_vi] = c_cid;
                    val_orig_cost[r_vi] = 1;
                    orig_cost[i_idx] = 1;
                },
                .bit_not, .neg => {
                    if (ops.len != 1) continue;
                    const ca = try EnsureLeaf(&eg, mod, func, limits, val_to_class, ops[0], r_ty, pbits) orelse continue;
                    const oc_a: u32 = if (ops[0] == .value) val_orig_cost[ops[0].value.toIndex().?] else 1;
                    const n_cid = try eg.add(limits, .{
                        .kind = kind,
                        .width = w,
                        .ty_raw = r_ty.raw(),
                        .a = ca,
                    }) orelse continue;
                    val_to_class[r_vi] = n_cid;
                    const tc = oc_a +| kind.cost();
                    val_orig_cost[r_vi] = tc;
                    orig_cost[i_idx] = tc;
                },
                .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
                    if (ops.len != 2) continue;
                    const ca = try EnsureLeaf(&eg, mod, func, limits, val_to_class, ops[0], r_ty, pbits) orelse continue;
                    const cb = try EnsureLeaf(&eg, mod, func, limits, val_to_class, ops[1], r_ty, pbits) orelse continue;
                    const oc_a: u32 = if (ops[0] == .value) val_orig_cost[ops[0].value.toIndex().?] else 1;
                    const oc_b: u32 = if (ops[1] == .value) val_orig_cost[ops[1].value.toIndex().?] else 1;
                    const n_cid = try eg.add(limits, .{
                        .kind = kind,
                        .width = w,
                        .ty_raw = r_ty.raw(),
                        .a = ca,
                        .b = cb,
                    }) orelse continue;
                    val_to_class[r_vi] = n_cid;
                    const tc = oc_a +| oc_b +| kind.cost();
                    val_orig_cost[r_vi] = tc;
                    orig_cost[i_idx] = tc;
                },
                .opaque_val => unreachable,
            }
        }

        if (eg.parents.items.len == 0) continue;
        const sat_iters = try eg.saturate(limits, budget);
        if (sat_iters == 0 and eg.total_enodes == 0) continue;

        var ext = try eg.extractAll(allocator);
        defer ext.deinit(allocator);

        const live_class_val = try allocator.alloc(ids.ValueId, eg.parents.items.len);
        defer allocator.free(live_class_val);
        @memset(live_class_val, .invalid);

        // Pre-seed all external/opaque leaf ValueIds so they are always reusable without materialization.
        for (0..eg.classes.items.len) |raw_cid| {
            const cid: EClassId = @intCast(raw_cid);
            if (eg.find(cid) != cid) continue;
            if (ext.best_node[cid]) |bn| {
                if (bn.kind == .opaque_val) {
                    const vid: ids.ValueId = @fromBackingInt(@intCast(bn.payload));
                    // Only pre-seed opaque values defined outside `blk` (func params / dominating blocks).
                    const vd = func.values.items[vid.toIndex().?].def;
                    const defined_here = switch (vd) {
                        .func_param => false,
                        .block_param => |bp| ids.BlockId.eql(bp.block, bid),
                        .inst_result => |ir| ids.BlockId.eql(func.insts.items[ir.inst.toIndex().?].block, bid),
                    };
                    if (!defined_here or vd == .block_param) {
                        live_class_val[cid] = vid;
                    }
                }
            }
        }

        var pos: usize = 0;
        while (pos < func.blocks.items[b_idx].insts.items.len) {
            if (!budget.consumeVisit(1)) break;
            const iid = func.blocks.items[b_idx].insts.items[pos];
            const i_idx = iid.toIndex().?;
            const inst = func.insts.items[i_idx];
            if (!inst.alive or orig_cost[i_idx] == 0) {
                // Record any alive pure instruction result in `live_class_val` if extracted as opaque.
                pos += 1;
                continue;
            }
            const res = func.instResults(iid) orelse {
                pos += 1;
                continue;
            };
            const r_val = res[0];
            const r_vi = r_val.toIndex().?;
            const root_cid = eg.find(val_to_class[r_vi]);

            if (ext.best_node[root_cid] != null and ext.best_cost[root_cid] < orig_cost[i_idx]) {
                if (!budget.consumeRewrite(1)) break;
                var insert_pos = pos;
                if (try materializeEClass(allocator, &eg, &ext, mod, func, bid, &insert_pos, root_cid, live_class_val, target)) |new_val| {
                    pos = insert_pos;
                    if (!ids.ValueId.eql(r_val, new_val)) {
                        _ = use_def_mod.replaceAllUses(func, r_val, new_val);
                        func.insts.items[i_idx].alive = false;
                        any_changed = true;
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O2-EGRAPH", .func = func_id, .kind = .applied, .reason = "extracted lower-cost pure expression" });
                    }
                }
            } else if (!live_class_val[root_cid].isValid()) {
                // Current instruction remains alive and accurately represents `root_cid` for downstream users.
                live_class_val[root_cid] = r_val;
            }
            pos += 1;
        }
    }

    if (any_changed) _ = mod.bumpRevision();
    return any_changed;
}

test "bounded e-graph simplifies distributive, associative, and De Morgan expressions deterministically" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const printer = @import("../hir/printer.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @egraph_test
        \\func @exprs(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %m3 = mul %x, 3
        \\    %m5 = mul %x, 5
        \\    %sum_m = add %m3, %m5
        \\    %a1 = add %sum_m, 10
        \\    %a2 = add %a1, 20
        \\    %sub_cancel = sub %a2, %y
        \\    %restored = add %sub_cancel, %y
        \\    %nx = not %x
        \\    %ny = not %y
        \\    %dm = and %nx, %ny
        \\    %out = xor %restored, %dm
        \\    ret %out
        \\}
        \\func @preserve_impure(%x: i64, %y: i64, %f: f64) -> i64 {
        \\entry:
        \\    %q = sdiv %x, %y
        \\    %c0 = const.f64 0.0
        \\    %fp = fadd %f, %c0
        \\    %ib = bitcast.i64 %fp
        \\    %out = add %q, %ib
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod_base = try parser.parse(&ctx, src, &diags);
    defer mod_base.deinit();
    try verifier.verify(&mod_base, &diags, .{});

    var mod_opt1 = try parser.parse(&ctx, src, &diags);
    defer mod_opt1.deinit();
    try verifier.verify(&mod_opt1, &diags, .{});

    var mod_opt2 = try parser.parse(&ctx, src, &diags);
    defer mod_opt2.deinit();
    try verifier.verify(&mod_opt2, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;
    var b1 = budget_mod.WorkBudget.forOptLevel(2);
    var b2 = budget_mod.WorkBudget.forOptLevel(2);
    const c1 = try run(std.testing.allocator, &mod_opt1, @fromBackingInt(0), tgt, .{}, &b1, null);
    const c2 = try run(std.testing.allocator, &mod_opt2, @fromBackingInt(0), tgt, .{}, &b2, null);
    try std.testing.expect(c1);
    try std.testing.expect(c2);
    try verifier.verify(&mod_opt1, &diags, .{});

    // Determinism: two independent runs emit identical canonical IR text.
    var p1: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer p1.deinit();
    try printer.printModule(&mod_opt1, &p1.writer);
    var p2: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer p2.deinit();
    try printer.printModule(&mod_opt2, &p2.writer);
    try std.testing.expectEqualStrings(p1.written(), p2.written());

    // Non-pure (`sdiv`, `fadd`) function must remain untouched.
    try std.testing.expect(!try run(std.testing.allocator, &mod_opt1, @fromBackingInt(1), tgt, .{}, &b1, null));

    // Differential equivalence vs reference interpreter across multiple inputs.
    for ([_]i64{ 0, 7, -19 }) |xv| {
        for ([_]i64{ 0, 13, -42 }) |yv| {
            var rb = try interp.runFunction(std.testing.allocator, &mod_base, "exprs", &.{ .{ .i64_val = @bitCast(xv) }, .{ .i64_val = @bitCast(yv) } }, .{ .target = tgt });
            defer rb.deinit();
            var ro = try interp.runFunction(std.testing.allocator, &mod_opt1, "exprs", &.{ .{ .i64_val = @bitCast(xv) }, .{ .i64_val = @bitCast(yv) } }, .{ .target = tgt });
            defer ro.deinit();
            try std.testing.expectEqual(rb.status.returned[0].i64_val, ro.status.returned[0].i64_val);
        }
    }
}

test "P1.2 regression: a value materialized in an earlier block and used by a later block stays in bounds" {
    // Found by bench-compile on a 400-function generated module at O2: rewriting `entry` creates new
    // values and `replaceAllUses` points the later blocks at them; the per-block tables were sized
    // once from the original value count, so the later blocks indexed past them.
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @egraph_cross_block
        \\func @f(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %m3 = mul %x, 3
        \\    %m5 = mul %x, 5
        \\    %s = add %m3, %m5
        \\    %a1 = add %s, 10
        \\    %a2 = add %a1, 20
        \\    %c = icmp.slt %x, %y
        \\    branch %c, lt, ge
        \\lt:
        \\    %u = add %a2, %y
        \\    %u2 = mul %u, 3
        \\    %u3 = add %u2, %a2
        \\    ret %u3
        \\ge:
        \\    %w = sub %a2, %y
        \\    %w2 = xor %w, %s
        \\    %w3 = add %w2, %s
        \\    ret %w3
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    var opt = try parser.parse(&ctx, src, &diags);
    defer opt.deinit();
    try verifier.verify(&opt, &diags, .{});
    const n_values_before = opt.functions.items[0].values.items.len;

    const tgt = target_mod.Target.x86_64_linux;
    var b = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expect(try run(std.testing.allocator, &opt, @fromBackingInt(0), tgt, .{}, &b, null));
    // The rewrite did add values that later blocks now use.
    try std.testing.expect(opt.functions.items[0].values.items.len > n_values_before);
    try verifier.verify(&opt, &diags, .{});

    const samples = [_]i64{ -7, -1, 0, 1, 2, 9, std.math.minInt(i64), std.math.maxInt(i64) };
    for (samples) |xv| {
        for (samples) |yv| {
            var rb = try interp.runFunction(std.testing.allocator, &base, "f", &.{ .{ .i64_val = @bitCast(xv) }, .{ .i64_val = @bitCast(yv) } }, .{ .target = tgt });
            defer rb.deinit();
            var ro = try interp.runFunction(std.testing.allocator, &opt, "f", &.{ .{ .i64_val = @bitCast(xv) }, .{ .i64_val = @bitCast(yv) } }, .{ .target = tgt });
            defer ro.deinit();
            try std.testing.expectEqual(rb.status.returned[0].i64_val, ro.status.returned[0].i64_val);
        }
    }
}
