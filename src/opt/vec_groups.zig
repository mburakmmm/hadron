//! P6.R15: accesses to interleaved channels, `a[s*i + k]` with s = 2 to 4, in vectorized loops.
//!
//! The accesses of one body to one row (same base, invariant offset, element size and stride) fall into
//! windows of `s` elements, counted from the smallest offset. The vector trip loads or stores a window
//! as `s` consecutive vectors and permutes them to one vector per channel, or back.
//!
//! - A window of stores must write all its channels, once each, and be the only window of its row. Loads
//!   of the same row then read what this iteration found there: they must come before the stores.
//! - A window of loads that lacks a channel would read bytes the body does not. It is accepted only
//!   when a lower window reads that channel, so that a later iteration reads the same element;
//!   `reserve` iterations are then left to the scalar loop, which makes that iteration exist.
//!
//! With 256-bit vectors, the values are held in columns (see `loop_vec_int.zig`). For a value held in one
//! vector that is the order of the iterations.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const va = @import("vec_analysis.zig");
const lv = @import("loop_vectorize.zig");

const Operand = module_mod.Operand;
const Error = lv.Error;
const T = types.TypePool;

pub const max_parts = 4;
pub const Parts = [max_parts]ids.ValueId;

fn intTy(bits: u16) ids.TypeId {
    return switch (bits) {
        8 => T.i8_id,
        16 => T.i16_id,
        32 => T.i32_id,
        else => T.i64_id,
    };
}

fn rowStart(plan: *const lv.Plan, x: lv.Access) i64 {
    var lo = x.offset;
    for (plan.accesses.items) |y| {
        if (x.sameRow(y)) lo = @min(lo, y.offset);
    }
    return lo;
}

fn window(plan: *const lv.Plan, x: lv.Access) i64 {
    return @divFloor(x.offset - rowStart(plan, x), x.stride);
}

/// The channel of `x` within its window.
pub fn channel(plan: *const lv.Plan, x: lv.Access) usize {
    return @intCast(@mod(x.offset - rowStart(plan, x), x.stride));
}

/// Address of element `stride * vi + off` of the row of `x`; a periodic index wraps before `off`.
pub fn addressIn(vb: anytype, x: lv.Access, iv_ty: ids.TypeId, vi: ids.ValueId, off: i64) Error!ids.ValueId {
    var idx = vi;
    if (x.period != 0) idx = try vb.binop(.bit_and, .{ .value = idx }, .{ .literal = .{ .int = x.period - 1 } }, iv_ty);
    if (x.stride != 1) idx = try vb.binop(.mul, .{ .value = idx }, .{ .literal = .{ .int = x.stride } }, iv_ty);
    if (x.base_off) |bo| idx = try vb.binop(.add, .{ .value = bo }, .{ .value = idx }, iv_ty);
    if (off != 0) idx = try vb.binop(.add, .{ .value = idx }, .{ .literal = .{ .int = off } }, iv_ty);
    return vb.value(.ptrindex, x.elem_ty, &.{ .{ .value = x.base }, .{ .value = idx } }, x.addr_res_ty, .none);
}

/// Both load, or both store, channels of one window.
pub fn sameWindow(plan: *const lv.Plan, x: lv.Access, y: lv.Access) bool {
    return x.is_store == y.is_store and x.sameRow(y) and window(plan, x) == window(plan, y);
}

/// Whether the window of `x` is handled at `x`: at its first load, or at its last store.
pub fn leads(plan: *const lv.Plan, x: lv.Access) bool {
    for (plan.accesses.items) |y| {
        if (sameWindow(plan, x, y) and (if (x.is_store) y.pos > x.pos else y.pos < x.pos)) return false;
    }
    return true;
}

fn isGroup(x: lv.Access) bool {
    return x.stride > 1;
}

/// Legality of all strided accesses; sets `plan.reserve`.
pub fn check(plan: *lv.Plan) ?lv.Reject {
    const all = plan.accesses.items;
    for (all) |x| {
        if (!isGroup(x)) continue;
        const w = window(plan, x);
        for (0..x.stride) |k| {
            var n: u32 = 0;
            var before: ?i64 = null; // the nearest lower window that loads channel k
            for (all) |y| {
                if (!x.sameRow(y) or channel(plan, y) != k or x.is_store != y.is_store) continue;
                const v = window(plan, y);
                if (v == w) n += 1 else if (v < w and !x.is_store) before = @max(before orelse v, v);
            }
            if (x.is_store and n != 1) return .non_affine_address;
            if (n != 0) continue;
            plan.reserve = @max(plan.reserve, std.math.cast(u32, w - (before orelse return .non_affine_address)) orelse return .non_affine_address);
        }
        if (plan.reserve > 8) return .non_affine_address;
        if (x.is_store) for (all) |y| {
            if (x.sameRow(y) and (window(plan, y) != w or (!y.is_store and y.pos > x.pos))) return .dependence_distance;
        };
    }
    return null;
}

/// Cost of joining the even lanes of two vectors (`uzp1`, `shufps`; narrow lanes on x86-64 are masked or
/// shifted in both, then packed).
pub fn packCost(ctx: *const lv.Ctx, bits: u32) u32 {
    return if (ctx.target.arch == .aarch64 or bits >= 32) 1 else 5;
}

/// Permutations of all strided accesses of a vector trip, in units of a simple vector operation.
pub fn cost(ctx: *const lv.Ctx, plan: *const lv.Plan) u64 {
    var sum: u64 = 0;
    for (plan.accesses.items) |x| {
        if (!isGroup(x) or !leads(plan, x)) continue;
        const bits: u32 = @intCast(8 * x.size);
        const vb: u32 = vecBits(ctx, plan, bits);
        const n: u64 = plan.vf * bits / vb;
        const pack = packCost(ctx, bits);
        const rounds: u64 = std.math.log2_int(u32, 128 / bits);
        if (vb == 256) sum += n * x.stride; // column exchange
        sum += n * switch (x.stride) {
            2 => if (x.is_store) 2 else 2 * pack,
            4 => if (x.is_store) 8 else 8 * pack,
            else => if (x.is_store) rounds * (3 * pack + @intFromBool(bits < 32)) else rounds * (if (bits == 64) @as(u64, 3) else 5),
        };
    }
    return sum;
}

/// Width of the vectors that hold elements of `bits` bits.
fn vecBits(ctx: *const lv.Ctx, plan: *const lv.Plan, bits: u32) u32 {
    return if (plan.mixed and bits == 32) 128 else ctx.vec_bits;
}

/// Permutations and addresses of one vector trip.
pub const Perm = struct {
    ctx: *lv.Ctx,
    plan: *const lv.Plan,
    vb: *va.Builder,
    vec_bits: u32,

    pub fn init(ctx: *lv.Ctx, plan: *const lv.Plan, vb: *va.Builder, bits: u32) Perm {
        return .{ .ctx = ctx, .plan = plan, .vb = vb, .vec_bits = vecBits(ctx, plan, bits) };
    }
    fn vecTy(self: *const Perm, bits: u16) Error!ids.TypeId {
        return self.ctx.mod.types.internVec(self.vec_bits / bits, intTy(bits));
    }
    /// Shuffles each column of `x` and `y` by `lanes`, the mask of a 128-bit vector.
    pub fn columns(self: *const Perm, x: ids.ValueId, y: ids.ValueId, ty: ids.TypeId, lanes: []const u32) Error!ids.ValueId {
        if (self.vec_bits == 128) return self.shuffle(x, y, ty, lanes);
        const l: u32 = @intCast(lanes.len);
        var m: [32]u32 = undefined;
        for (0..2) |c| for (lanes, 0..) |k, i| {
            const col = @as(u32, @intCast(c)) * l;
            m[col + i] = col + if (k < l) k else k + l;
        };
        return self.shuffle(x, y, ty, m[0 .. 2 * lanes.len]);
    }
    /// The vector of column `cx` of `x` and column `cy` of `y`.
    pub fn join(self: *const Perm, x: ids.ValueId, cx: u32, y: ids.ValueId, cy: u32, bits: u16) Error!ids.ValueId {
        const l: u32 = 128 / @as(u32, bits);
        var m: [32]u32 = undefined;
        for (0..l) |i| {
            m[i] = @as(u32, @intCast(i)) + cx * l;
            m[l + i] = @as(u32, @intCast(i)) + (2 + cy) * l;
        }
        return self.shuffle(x, y, try self.vecTy(bits), m[0 .. 2 * l]);
    }
    /// Memory order <-> columns: `in` holds `2 * in.len` consecutive 16-byte pieces. Vector k of the
    /// result holds pieces k and `in.len + k`.
    pub fn toColumns(self: *const Perm, in: []const ids.ValueId, out: []ids.ValueId, bits: u16) Error!void {
        const l: u32 = @intCast(in.len);
        for (out[0..l], 0..) |*o, i| {
            const k: u32 = @intCast(i);
            o.* = if (l == 1) in[0] else try self.join(in[k / 2], k % 2, in[(l + k) / 2], (l + k) % 2, bits);
        }
    }
    pub fn fromColumns(self: *const Perm, in: []const ids.ValueId, out: []ids.ValueId, bits: u16) Error!void {
        const l: u32 = @intCast(in.len);
        for (out[0..l], 0..) |*o, i| {
            const p: u32 = @intCast(2 * i);
            o.* = if (l == 1) in[0] else try self.join(in[p % l], p / l, in[(p + 1) % l], (p + 1) / l, bits);
        }
    }
    pub fn shuffle(self: *const Perm, x: ids.ValueId, y: ids.ValueId, ty: ids.TypeId, lanes: []const u32) Error!ids.ValueId {
        const func = self.ctx.func;
        const start = func.shuffle_indices.items.len;
        try func.shuffle_indices.appendSlice(self.ctx.allocator, lanes);
        return self.vb.value(.shuffle, T.void_id, &.{ .{ .value = x }, .{ .value = y } }, ty, .{ .shuffle_mask = .{ .start = @intCast(start), .len = @intCast(lanes.len) } });
    }
    pub fn cast(self: *const Perm, x: ids.ValueId, ty: ids.TypeId) Error!ids.ValueId {
        if (ids.TypeId.eql(va.valueType(self.vb.func, x), ty)) return x;
        return self.vb.value(.bitcast, ty, &.{.{ .value = x }}, ty, .none);
    }
    /// Lanes of the lower (`half` = 0) or upper halves of `x` and `y`, in turn.
    pub fn zip(self: *const Perm, x: ids.ValueId, y: ids.ValueId, bits: u16, half: u32) Error!ids.ValueId {
        const lanes: u32 = 128 / bits;
        var m: [16]u32 = undefined;
        for (0..lanes) |i| m[i] = @as(u32, @intCast(i / 2)) + half * lanes / 2 + @as(u32, @intCast(i % 2)) * lanes;
        return self.columns(x, y, try self.vecTy(bits), m[0..lanes]);
    }
    /// Even (`odd` = 0) or odd lanes of `x`, then of `y`.
    pub fn unzip(self: *const Perm, x: ids.ValueId, y: ids.ValueId, bits: u16, odd: u32) Error!ids.ValueId {
        const lanes: u32 = 128 / bits;
        var m: [16]u32 = undefined;
        for (0..lanes) |i| m[i] = 2 * @as(u32, @intCast(i)) + odd;
        return self.columns(x, y, try self.vecTy(bits), m[0..lanes]);
    }
    /// Address of element `stride * vi + off` of the row of `x`.
    pub fn address(self: *const Perm, x: lv.Access, vi: ids.ValueId, off: i64) Error!ids.ValueId {
        return addressIn(self.vb, x, self.plan.iv.ty, vi, off);
    }

    /// Address and attributes of vector `k` of the window of `x`, for the iterations from `vi + first`.
    fn slot(self: *const Perm, x: lv.Access, vi: ids.ValueId, first: u32, k: usize) Error!ids.ValueId {
        const lo = rowStart(self.plan, x) + window(self.plan, x) * x.stride;
        const lanes: i64 = self.vec_bits / @as(u32, @intCast(8 * x.size));
        return self.address(x, vi, lo + @as(i64, x.stride) * first + lanes * @as(i64, @intCast(k)));
    }

    /// Other vectors of a window are aligned like one element at most.
    fn attrs(x: lv.Access) module_mod.MemAttrs {
        var m = x.mem;
        if (m.align_bytes) |a| m.align_bytes = @min(a, @as(u32, @intCast(x.size)));
        return m;
    }

    /// Loads the window of `x`: `out[k]` receives the `n` vectors of channel k, with integer lanes.
    pub fn load(self: *const Perm, x: lv.Access, vi: ids.ValueId, first: u32, n: u32, out: *[4]Parts) Error!void {
        const bits: u16 = @intCast(8 * x.size);
        const ty = try self.vecTy(bits);
        const st = x.stride;
        var mem: [4 * max_parts]ids.ValueId = undefined;
        const total = n * st;
        for (mem[0..total], 0..) |*o, k| {
            const addr = try self.slot(x, vi, first, k);
            o.* = try self.vb.value(.load, ty, &.{.{ .value = addr }}, ty, .{ .mem_attrs = attrs(x) });
        }
        if (self.vec_bits == 256) {
            const in = mem;
            try self.toColumns(in[0..total], mem[0..total], bits);
        }
        for (0..n) |p| {
            const v = mem[p * st ..][0..st];
            switch (st) {
                2 => for (0..2) |k| {
                    out[k][p] = try self.unzip(v[0], v[1], bits, @intCast(k));
                },
                4 => for (0..2) |k| {
                    const lo2 = try self.unzip(v[0], v[1], bits, @intCast(k));
                    const hi2 = try self.unzip(v[2], v[3], bits, @intCast(k));
                    for (0..2) |q| out[k + 2 * q][p] = try self.unzip(lo2, hi2, bits, @intCast(q));
                },
                else => {
                    try self.split3(v[0..3], bits);
                    for (0..3) |k| out[k][p] = v[k];
                },
            }
        }
    }

    /// Stores the window of `x`; `ch[k]` holds the `n` vectors of channel k.
    pub fn store(self: *const Perm, x: lv.Access, vi: ids.ValueId, first: u32, n: u32, ch: *const [4]Parts) Error!void {
        const bits: u16 = @intCast(8 * x.size);
        const ty = try self.vecTy(bits);
        const st = x.stride;
        var mem: [4 * max_parts]ids.ValueId = undefined;
        const total = n * st;
        for (0..n) |p| {
            const v = mem[p * st ..][0..st];
            for (v, 0..) |*o, k| o.* = try self.cast(ch[k][p], ty);
            switch (st) {
                2 => {
                    const in = v[0..2].*;
                    for (0..2) |h| v[h] = try self.zip(in[0], in[1], bits, @intCast(h));
                },
                4 => {
                    const in = v[0..4].*;
                    for (0..2) |h| {
                        const even = try self.zip(in[0], in[2], bits, @intCast(h));
                        const odd = try self.zip(in[1], in[3], bits, @intCast(h));
                        for (0..2) |q| v[2 * h + q] = try self.zip(even, odd, bits, @intCast(q));
                    }
                },
                else => try self.join3(v[0..3], bits),
            }
        }
        if (self.vec_bits == 256) {
            const in = mem;
            try self.fromColumns(in[0..total], mem[0..total], bits);
        }
        for (mem[0..total], 0..) |v, k| {
            const addr = try self.slot(x, vi, first, k);
            _ = try self.vb.emit(.store, T.void_id, &.{ .{ .value = addr }, .{ .value = v } }, null, .{ .mem_attrs = attrs(x) });
        }
    }

    /// Three channels in element order -> one vector each. One round interleaves the first and the second
    /// half of the 3 * lanes elements: element p moves to 2p mod (3 * lanes - 1). After log2(lanes)
    /// rounds, element 3i + k is at i + lanes * k.
    fn split3(self: *const Perm, v: *[3]ids.ValueId, bits: u16) Error!void {
        const ty = try self.vecTy(bits);
        const lanes: u32 = 128 / @as(u32, bits);
        for (0..std.math.log2_int(u32, lanes)) |_| {
            const pairs = [3][2]u8{ .{ 0, 1 }, .{ 0, 2 }, .{ 1, 2 } };
            var w: [3]ids.ValueId = undefined;
            for (&w, pairs, 0..) |*o, q, k| {
                const upper: usize = if (k == 1) 0 else 1; // which of the two gives its upper half
                if (lanes == 2) {
                    o.* = try self.columns(v[q[0]], v[q[1]], ty, if (k == 1) &.{ 1, 2 } else &.{ 0, 3 });
                    continue;
                }
                const words = try self.vecTy(64);
                const u = try self.cast(v[q[upper]], words);
                var in = [2]ids.ValueId{ v[q[0]], v[q[1]] };
                in[upper] = try self.cast(try self.columns(u, u, words, &.{ 1, 1 }), ty);
                o.* = try self.zip(in[0], in[1], bits, 0);
            }
            v.* = w;
        }
    }

    /// The inverse of `split3`: one round takes the even elements of the three vectors, then the odd ones.
    fn join3(self: *const Perm, v: *[3]ids.ValueId, bits: u16) Error!void {
        const ty = try self.vecTy(bits);
        const lanes: u32 = 128 / @as(u32, bits);
        for (0..std.math.log2_int(u32, lanes)) |_| {
            const mid = switch (lanes) {
                2 => try self.columns(v[2], v[0], ty, &.{ 0, 3 }),
                4 => try self.columns(v[2], v[0], ty, &.{ 0, 2, 5, 7 }),
                else => blk: {
                    // Both CPUs join even lanes; the odd ones become even ones first.
                    const wide = try self.vecTy(2 * bits);
                    const by = try self.vb.splat(wide, try self.vb.constant(intTy(2 * bits), .{ .int = bits }));
                    const odd = try self.vb.binop(.lshr, .{ .value = try self.cast(v[0], wide) }, .{ .value = by }, wide);
                    break :blk try self.unzip(v[2], try self.cast(odd, ty), bits, 0);
                },
            };
            const first = try self.unzip(v[0], v[1], bits, 0);
            const last = try self.unzip(v[1], v[2], bits, 1);
            v.* = .{ first, mid, last };
        }
    }
};

test "P6.R15 channels: which rows of loads and stores become vectors" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const opcodes = @import("../hir/opcodes.zig");
    const pipeline = @import("pipeline.zig");
    const alloc = std.testing.allocator;
    // The body loads channels `loads` of %p and stores channels `stores` of %q, both `3 * i + channel`.
    const Case = struct { q: []const u8 = "%q", loads: []const u8, stores: []const u8, late: []const u8 = "", vector: bool };
    for ([_]Case{
        .{ .loads = "012", .stores = "012", .vector = true },
        .{ .loads = "021", .stores = "201", .vector = true },
        .{ .loads = "012", .stores = "01", .vector = false }, // channel 2 of %q must stay as it is
        .{ .loads = "02", .stores = "012", .vector = false }, // channel 1 of %p is never read
        .{ .loads = "012345", .stores = "012", .vector = true }, // the next record as well
        .{ .loads = "01235", .stores = "012", .vector = true }, // its channel 1 is read one trip later
        .{ .loads = "01345", .stores = "012", .vector = false }, // channel 2 of the first record is not
        .{ .q = "%p", .loads = "012", .stores = "012", .vector = true }, // in place
        .{ .q = "%p", .loads = "012345", .stores = "012", .vector = false }, // reads what the next trip writes
        .{ .q = "%p", .loads = "012", .stores = "012", .late = "1", .vector = false }, // reads its own store
    }) |c| {
        var src: std.Io.Writer.Allocating = .init(alloc);
        defer src.deinit();
        const w = &src.writer;
        try w.writeAll("hir 0.1\nmodule @m\nfunc @f(%p: ptr, %q: ptr, %r: ptr, %n: isize) -> void [cc(c), export] {\nentry:\n    jump h(0)\nh(%i: isize):\n    %c = icmp.slt %i, %n\n    branch %c, b, x\nb:\n    %k = mul %i, 3\n    %s = const.f32 1.5\n");
        for (c.loads, 0..) |ch, k| try w.print("    %i{d} = add %k, {c}\n    %p{d} = ptrindex.f32 %p, %i{d}\n    %v{d} = load.f32 %p{d} [align(4)]\n", .{ k, ch, k, k, k, k });
        for (c.stores, 0..) |ch, k| try w.print("    %x{d} = fmul %v{d}, %s\n    %j{d} = add %k, {c}\n    %q{d} = ptrindex.f32 {s}, %j{d}\n    store %q{d}, %x{d} [align(4)]\n", .{ k, k % c.loads.len, k, ch, k, c.q, k, k, k });
        for (c.late) |ch| try w.print("    %il = add %k, {c}\n    %pl = ptrindex.f32 %p, %il\n    %vl = load.f32 %pl [align(4)]\n    %rl = ptrindex.f32 %r, %i\n    store %rl, %vl [align(4)]\n", .{ch});
        try w.writeAll("    %i_1 = add %i, 1\n    jump h(%i_1)\nx:\n    ret\n}\n");
        for ([_]@import("../target/target.zig").Target{ .x86_64_linux, .aarch64_macos }) |t| {
            var ctx = context.Context.init(alloc, .{});
            defer ctx.deinit() catch unreachable;
            var diags = diag.DiagnosticBag.init(alloc, 16);
            defer diags.deinit();
            var mod = try parser.parse(&ctx, src.written(), &diags);
            defer mod.deinit();
            try verifier.verify(&mod, &diags, .{});
            _ = try pipeline.run(alloc, &mod, t, .o2, null);
            try verifier.verify(&mod, &diags, .{});
            // Three consecutive vectors of channels; SLP makes vectors of at most one record.
            var loads: u32 = 0;
            for (mod.functions.items[0].insts.items) |inst| {
                if (inst.alive and opcodes.fromId(inst.opcode) == .load and mod.types.get(inst.ty).? == .vec) loads += 1;
            }
            errdefer std.debug.print("loads {s} stores {s} {s} {t}: {d}\n", .{ c.loads, c.stores, c.q, t.arch, loads });
            try std.testing.expectEqual(c.vector, loads >= 3);
        }
    }
}
