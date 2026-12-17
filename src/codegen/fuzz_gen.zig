//! Seeded random HIR generator for native differential testing (M05H/H02).
//!
//! `generateModule` produces a verified-by-construction module of `funcs` exported functions
//! `@fz<k>(%a: i64, %b: i64, %d: f64, %f: f32) -> i64 [cc(c)]` mixing integer (i8..i64), FP
//! (f32/f64 incl. NaN payload and signed-zero constants), conversions, fixed vectors, a branch
//! diamond with block arguments, a bounded counted loop and stack memory. Every value defined in
//! the function's outer scope is folded into the returned i64 (FP values through `bitcast`), so
//! native results are compared bit-exactly, including HIR §5.2 NaN canonicalization.
//!
//! Only trap-free forms are generated: shift amounts are masked, divisors forced non-zero (and
//! positive for signed division), FP-to-int conversions saturate. A trap in the interpreter is
//! therefore a generator bug and is reported as `error.ReferenceFailed`.
//!
//! `driverC` evaluates every function on a seeded input set in the reference interpreter and
//! returns a C program that calls the native object and compares (exit 0 = all equal).
const std = @import("std");
const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const parser = @import("../hir/parser.zig");
const verifier = @import("../hir/verifier.zig");
const interp = @import("../interp/interp.zig");
const target_mod = @import("../target/target.zig");

pub const Error = error{ ReferenceFailed, OutOfMemory } || std.Io.Writer.Error;

pub const Options = struct {
    seed: u64,
    funcs: u32 = 48,
    /// `ffloor/fceil/ftrunc/froundeven`; x86-64 needs SSE4.1, so SSE2-baseline variants disable it.
    /// When enabled, the first function always contains one so the module needs the feature.
    rounding: bool = true,
    vectors: bool = true,
    inputs: u32 = 12,
};

const Ty = enum(u4) {
    i8,
    i16,
    i32,
    i64,
    f32,
    f64,
    bool,
    v4i32,
    v2i64,
    v4f32,
    v2f64,
    v4bool,
    v2bool,

    fn name(t: Ty) []const u8 {
        return switch (t) {
            .i8 => "i8",
            .i16 => "i16",
            .i32 => "i32",
            .i64 => "i64",
            .f32 => "f32",
            .f64 => "f64",
            .bool => "bool",
            .v4i32 => "vec<4, i32>",
            .v2i64 => "vec<2, i64>",
            .v4f32 => "vec<4, f32>",
            .v2f64 => "vec<2, f64>",
            .v4bool => "vec<4, bool>",
            .v2bool => "vec<2, bool>",
        };
    }
    fn bits(t: Ty) u32 {
        return switch (t) {
            .i8 => 8,
            .i16 => 16,
            .i32, .f32 => 32,
            .i64, .f64 => 64,
            else => 0,
        };
    }
    fn isInt(t: Ty) bool {
        return t == .i8 or t == .i16 or t == .i32 or t == .i64;
    }
    fn isFp(t: Ty) bool {
        return t == .f32 or t == .f64;
    }
    fn lane(t: Ty) Ty {
        return switch (t) {
            .v4i32 => .i32,
            .v2i64 => .i64,
            .v4f32 => .f32,
            .v2f64 => .f64,
            else => unreachable,
        };
    }
    fn lanes(t: Ty) u32 {
        return switch (t) {
            .v4i32, .v4f32, .v4bool => 4,
            .v2i64, .v2f64, .v2bool => 2,
            else => unreachable,
        };
    }
    fn maskOf(t: Ty) Ty {
        return if (lanes(t) == 4) .v4bool else .v2bool;
    }
};
const n_ty = @typeInfo(Ty).@"enum".field_names.len;

const f64_specials = [_]u64{
    0x0000000000000000, 0x8000000000000000, 0x3ff8000000000000, 0xc002000000000000,
    0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000123, 0x7ff0000000000001,
    0xfff8000000000000, 0x0000000000000001, 0x7fefffffffffffff, 0x43e0000000000000,
    0xc3e0000000000000, 0x4330000000000000, 0x3fe0000000000000, 0x4004000000000000,
};
const f32_specials = [_]u32{
    0x00000000, 0x80000000, 0x3fc00000, 0xc0100000, 0x7f800000, 0xff800000, 0x7fc00123, 0x7f800001,
    0xffc00000, 0x00000001, 0x7f7fffff, 0x5f000000, 0x4f000000, 0x3f000000, 0x40200000, 0xbf000000,
};
const int_specials = [_]u64{
    0,                  1,          0xffffffffffffffff, 0x8000000000000000,
    0x7fffffffffffffff, 0x80,       0xff,               0x7fffffff,
    0x80000000,         0xffffffff, 63,                 64,
    0x8000,             0xffff8000, 0x0123456789abcdef, 0xfedcba9876543210,
};

const Gen = struct {
    a: std.mem.Allocator,
    rng: std.Random,
    out: *std.Io.Writer,
    opts: Options,
    pool: [n_ty]std.ArrayList([]const u8) = @splat(.empty),
    next: u32 = 0,
    label: u32 = 0,
    rounding_left: bool,

    fn chance(g: *Gen, pct: u32) bool {
        return g.rng.uintLessThan(u32, 100) < pct;
    }

    fn fresh(g: *Gen) Error![]const u8 {
        g.next += 1;
        return std.fmt.allocPrint(g.a, "%v{d}", .{g.next});
    }

    fn add(g: *Gen, t: Ty, name: []const u8) Error!void {
        try g.pool[@backingInt(t)].append(g.a, name);
    }

    /// Emits `<fresh> = <text>` and records the result in the pool of `t`.
    fn def(g: *Gen, t: Ty, comptime fmt: []const u8, args: anytype) Error![]const u8 {
        const n = try g.fresh();
        try g.out.print("    {s} = " ++ fmt ++ "\n", .{n} ++ args);
        try g.add(t, n);
        return n;
    }

    fn lens(g: *Gen) [n_ty]usize {
        var l: [n_ty]usize = undefined;
        for (&g.pool, 0..) |p, i| l[i] = p.items.len;
        return l;
    }
    fn restore(g: *Gen, l: [n_ty]usize) void {
        for (&g.pool, 0..) |*p, i| p.shrinkRetainingCapacity(l[i]);
    }

    fn pickExisting(g: *Gen, t: Ty) ?[]const u8 {
        const p = g.pool[@backingInt(t)].items;
        if (p.len == 0) return null;
        // Bias towards recent values so expressions chain instead of staying shallow.
        if (p.len > 3 and g.chance(60)) return p[p.len - 1 - g.rng.uintLessThan(usize, 3)];
        return p[g.rng.uintLessThan(usize, p.len)];
    }

    fn pick(g: *Gen, t: Ty) Error![]const u8 {
        if (g.pickExisting(t)) |v| return v;
        return g.seed(t);
    }

    /// Creates a first value of `t` from the parameters (or constants).
    fn seed(g: *Gen, t: Ty) Error![]const u8 {
        return switch (t) {
            .i64 => try g.constInt(.i64),
            .i32, .i16, .i8 => try g.def(t, "trunc.{s} {s}", .{ t.name(), try g.pick(.i64) }),
            .f64 => try g.constFp(.f64),
            .f32 => try g.constFp(.f32),
            .bool => try g.def(.bool, "icmp.slt {s}, {s}", .{ try g.pick(.i64), try g.pick(.i64) }),
            .v4i32, .v2i64, .v4f32, .v2f64 => try g.def(t, "splat.{s} {s}", .{ t.name(), try g.pick(t.lane()) }),
            .v4bool, .v2bool => blk: {
                const vt: Ty = if (t == .v4bool) .v4i32 else .v2i64;
                break :blk try g.def(t, "icmp.slt {s}, {s}", .{ try g.pick(vt), try g.pick(vt) });
            },
        };
    }

    fn constInt(g: *Gen, t: Ty) Error![]const u8 {
        const raw: u64 = if (g.chance(60)) int_specials[g.rng.uintLessThan(usize, int_specials.len)] else g.rng.int(u64);
        const w = t.bits();
        const masked: u64 = if (w == 64) raw else raw & ((@as(u64, 1) << @intCast(w)) - 1);
        return g.def(t, "const.{s} {d}", .{ t.name(), masked });
    }

    fn constFp(g: *Gen, t: Ty) Error![]const u8 {
        if (t == .f64) {
            const v = if (g.chance(75)) f64_specials[g.rng.uintLessThan(usize, f64_specials.len)] else g.rng.int(u64);
            return g.def(.f64, "const.f64 bits<f64>(0x{x:0>16})", .{v});
        }
        const v = if (g.chance(75)) f32_specials[g.rng.uintLessThan(usize, f32_specials.len)] else g.rng.int(u32);
        return g.def(.f32, "const.f32 bits<f32>(0x{x:0>8})", .{v});
    }

    fn randInt(g: *Gen) Ty {
        const r = g.rng.uintLessThan(u32, 10);
        return if (r < 4) .i64 else if (r < 8) .i32 else if (r < 9) .i16 else .i8;
    }

    fn genInt(g: *Gen, t: Ty) Error!void {
        const w = t.bits();
        const tn = t.name();
        switch (g.rng.uintLessThan(u32, 16)) {
            0, 1, 2 => {
                const ops = [_][]const u8{ "add", "sub", "mul", "and", "or", "xor" };
                _ = try g.def(t, "{s} {s}, {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t), try g.pick(t) });
            },
            3 => {
                const ops = [_][]const u8{ "add.saturating.s", "add.saturating.u", "sub.saturating.s", "sub.saturating.u", "mul.saturating.s", "mul.saturating.u" };
                _ = try g.def(t, "{s} {s}, {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t), try g.pick(t) });
            },
            4 => {
                const m = try g.fresh();
                try g.out.print("    {s} = and {s}, {d}\n", .{ m, try g.pick(t), w - 1 });
                const ops = [_][]const u8{ "shl", "lshr", "ashr" };
                _ = try g.def(t, "{s} {s}, {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t), m });
            },
            5 => _ = try g.def(t, "{s} {s}, {s}", .{ if (g.chance(50)) "rotl" else "rotr", try g.pick(t), try g.pick(t) }),
            6 => {
                const d = try g.fresh();
                try g.out.print("    {s} = or {s}, 1\n", .{ d, try g.pick(t) });
                _ = try g.def(t, "{s} {s}, {s}", .{ if (g.chance(50)) "udiv" else "urem", try g.pick(t), d });
            },
            7 => {
                // Positive non-zero divisor: no division_by_zero and no MIN / -1 overflow.
                const p = try g.fresh();
                const maxpos: u64 = (@as(u64, 1) << @intCast(w - 1)) - 1;
                try g.out.print("    {s} = and {s}, {d}\n", .{ p, try g.pick(t), maxpos });
                const d = try g.fresh();
                try g.out.print("    {s} = or {s}, 1\n", .{ d, p });
                _ = try g.def(t, "{s} {s}, {s}", .{ if (g.chance(50)) "sdiv" else "srem", try g.pick(t), d });
            },
            8 => {
                const ops = [_][]const u8{ "not", "neg", "popcnt", "clz", "ctz", "bitrev", "bswap" };
                const n: usize = if (w == 8) ops.len - 1 else ops.len;
                _ = try g.def(t, "{s} {s}", .{ ops[g.rng.uintLessThan(usize, n)], try g.pick(t) });
            },
            9 => _ = try g.def(t, "select {s}, {s}, {s}", .{ try g.pick(.bool), try g.pick(t), try g.pick(t) }),
            10 => {
                const s = g.randInt();
                if (s == t) return g.genInt(t);
                const op: []const u8 = if (s.bits() > w) "trunc" else if (g.chance(50)) "zext" else "sext";
                _ = try g.def(t, "{s}.{s} {s}", .{ op, tn, try g.pick(s) });
            },
            11 => _ = try g.def(t, "booltoint.{s} {s}", .{ tn, try g.pick(.bool) }),
            12 => {
                if (w < 32) return g.genInt(t);
                const src: Ty = if (g.chance(50)) .f64 else .f32;
                _ = try g.def(t, "{s}.{s} {s}", .{ if (g.chance(50)) "fptosi.saturating" else "fptoui.saturating", tn, try g.pick(src) });
            },
            13 => {
                if (w < 32) return g.genInt(t);
                _ = try g.def(t, "bitcast.{s} {s}", .{ tn, try g.pick(if (w == 64) .f64 else .f32) });
            },
            14 => {
                if (!g.opts.vectors or w < 32) return g.genInt(t);
                const vt: Ty = if (w == 64) .v2i64 else .v4i32;
                if (g.chance(50)) {
                    _ = try g.def(t, "extractlane {s}, {d}", .{ try g.pick(vt), g.rng.uintLessThan(u32, vt.lanes()) });
                } else {
                    const ops = [_][]const u8{ "reduce.add", "reduce.xor", "reduce.and", "reduce.or", "reduce.min.s", "reduce.max.u" };
                    _ = try g.def(t, "{s} {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(vt) });
                }
            },
            else => _ = try g.constInt(t),
        }
    }

    fn genFp(g: *Gen, t: Ty) Error!void {
        const tn = t.name();
        const other: Ty = if (t == .f64) .f32 else .f64;
        switch (g.rng.uintLessThan(u32, 13)) {
            0, 1, 2 => {
                const ops = [_][]const u8{ "fadd", "fsub", "fmul", "fdiv", "fmin", "fmax", "fminnum", "fmaxnum", "fcopysign" };
                _ = try g.def(t, "{s} {s}, {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t), try g.pick(t) });
            },
            3 => {
                const ops = [_][]const u8{ "fsqrt", "fneg", "fabs" };
                _ = try g.def(t, "{s} {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t) });
            },
            4 => {
                if (!g.opts.rounding) return g.genFp(t);
                try g.rounding(t);
            },
            5 => {
                const src: Ty = if (g.chance(50)) .i64 else .i32;
                _ = try g.def(t, "{s}.{s} {s}", .{ if (g.chance(50)) "sitofp" else "uitofp", tn, try g.pick(src) });
            },
            6 => _ = try g.def(t, "{s}.{s} {s}", .{ if (t == .f64) "fpext" else "fptrunc", tn, try g.pick(other) }),
            7 => _ = try g.def(t, "bitcast.{s} {s}", .{ tn, try g.pick(if (t == .f64) .i64 else .i32) }),
            8 => _ = try g.def(t, "select {s}, {s}, {s}", .{ try g.pick(.bool), try g.pick(t), try g.pick(t) }),
            9 => {
                if (!g.opts.vectors) return g.genFp(t);
                const vt: Ty = if (t == .f64) .v2f64 else .v4f32;
                if (g.chance(50)) {
                    _ = try g.def(t, "extractlane {s}, {d}", .{ try g.pick(vt), g.rng.uintLessThan(u32, vt.lanes()) });
                } else {
                    const ops = [_][]const u8{ "reduce.fadd", "reduce.fmin", "reduce.fmax" };
                    _ = try g.def(t, "{s} {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(vt) });
                }
            },
            else => _ = try g.constFp(t),
        }
    }

    fn rounding(g: *Gen, t: Ty) Error!void {
        const ops = [_][]const u8{ "ffloor", "fceil", "ftrunc", "froundeven" };
        _ = try g.def(t, "{s} {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t) });
        g.rounding_left = false;
    }

    fn genBool(g: *Gen) Error!void {
        switch (g.rng.uintLessThan(u32, 3)) {
            0 => {
                const ccs = [_][]const u8{ "eq", "ne", "slt", "sle", "sgt", "sge", "ult", "ule", "ugt", "uge" };
                const t = g.randInt();
                _ = try g.def(.bool, "icmp.{s} {s}, {s}", .{ ccs[g.rng.uintLessThan(usize, ccs.len)], try g.pick(t), try g.pick(t) });
            },
            1 => {
                const ccs = [_][]const u8{ "oeq", "one", "olt", "ole", "ogt", "oge", "ord", "ueq", "une", "ult", "ule", "ugt", "uge", "uno" };
                const t: Ty = if (g.chance(50)) .f64 else .f32;
                _ = try g.def(.bool, "fcmp.{s} {s}, {s}", .{ ccs[g.rng.uintLessThan(usize, ccs.len)], try g.pick(t), try g.pick(t) });
            },
            else => {
                const t: Ty = if (g.chance(50)) .f64 else .f32;
                _ = try g.def(.bool, "{s} {s}", .{ if (g.chance(50)) "fisnan" else "fisinf", try g.pick(t) });
            },
        }
    }

    fn genVec(g: *Gen, t: Ty) Error!void {
        const lt = t.lane();
        const fp = lt.isFp();
        switch (g.rng.uintLessThan(u32, 8)) {
            0, 1, 2 => {
                const iops = [_][]const u8{ "add", "sub", "mul", "and", "or", "xor" };
                const fops = [_][]const u8{ "fadd", "fsub", "fmul", "fdiv", "fmin", "fmax" };
                const op = if (fp) fops[g.rng.uintLessThan(usize, fops.len)] else iops[g.rng.uintLessThan(usize, iops.len)];
                _ = try g.def(t, "{s} {s}, {s}", .{ op, try g.pick(t), try g.pick(t) });
            },
            3 => {
                if (!fp) return g.genVec(t);
                const ops = [_][]const u8{ "fsqrt", "fneg", "fabs" };
                _ = try g.def(t, "{s} {s}", .{ ops[g.rng.uintLessThan(usize, ops.len)], try g.pick(t) });
            },
            4 => _ = try g.def(t, "insertlane {s}, {s}, {d}", .{ try g.pick(t), try g.pick(lt), g.rng.uintLessThan(u32, t.lanes()) }),
            5 => {
                const n = t.lanes();
                var idx: [4]u32 = undefined;
                for (idx[0..n]) |*i| i.* = g.rng.uintLessThan(u32, 2 * n);
                if (n == 4) {
                    _ = try g.def(t, "shuffle {s}, {s}, [{d}, {d}, {d}, {d}]", .{ try g.pick(t), try g.pick(t), idx[0], idx[1], idx[2], idx[3] });
                } else {
                    _ = try g.def(t, "shuffle {s}, {s}, [{d}, {d}]", .{ try g.pick(t), try g.pick(t), idx[0], idx[1] });
                }
            },
            6 => {
                const mt = t.maskOf();
                const m = if (g.pickExisting(mt)) |m| m else blk: {
                    if (fp) break :blk try g.def(mt, "fcmp.olt {s}, {s}", .{ try g.pick(t), try g.pick(t) });
                    break :blk try g.def(mt, "icmp.ult {s}, {s}", .{ try g.pick(t), try g.pick(t) });
                };
                _ = try g.def(t, "vselect {s}, {s}, {s}", .{ m, try g.pick(t), try g.pick(t) });
            },
            else => _ = try g.def(t, "splat.{s} {s}", .{ t.name(), try g.pick(lt) }),
        }
    }

    fn genOne(g: *Gen) Error!void {
        const r = g.rng.uintLessThan(u32, 100);
        if (r < 40) return g.genInt(g.randInt());
        if (r < 65) return g.genFp(if (g.chance(55)) .f64 else .f32);
        if (r < 75 or !g.opts.vectors) return g.genBool();
        const vts = [_]Ty{ .v4i32, .v2i64, .v4f32, .v2f64 };
        return g.genVec(vts[g.rng.uintLessThan(usize, vts.len)]);
    }

    fn genOps(g: *Gen, n: u32) Error!void {
        for (0..n) |_| try g.genOne();
    }

    fn diamond(g: *Gen) Error!void {
        g.label += 1;
        const k = g.label;
        const c = try g.pick(.bool);
        try g.out.print("    branch {s}, t{d}, e{d}\n", .{ c, k, k });
        const saved = g.lens();
        inline for (.{ "t", "e" }) |arm| {
            try g.out.print("{s}{d}:\n", .{ arm, k });
            try g.genOps(2 + g.rng.uintLessThan(u32, 5));
            try g.out.print("    jump j{d}({s}, {s})\n", .{ k, try g.pick(.i64), try g.pick(.f64) });
            g.restore(saved);
        }
        const pi = try g.fresh();
        const pf = try g.fresh();
        try g.out.print("j{d}({s}: i64, {s}: f64):\n", .{ k, pi, pf });
        try g.add(.i64, pi);
        try g.add(.f64, pf);
    }

    fn loop(g: *Gen) Error!void {
        g.label += 1;
        const k = g.label;
        const n = try g.fresh();
        try g.out.print("    {s} = and {s}, 15\n", .{ n, try g.pick(.i64) });
        try g.out.print("    jump l{d}(0, {s}, {s})\n", .{ k, try g.pick(.i64), try g.pick(.f64) });
        const saved = g.lens();
        const i = try g.fresh();
        const acc = try g.fresh();
        const fa = try g.fresh();
        const c = try g.fresh();
        try g.out.print("l{d}({s}: i64, {s}: i64, {s}: f64):\n", .{ k, i, acc, fa });
        try g.out.print("    {s} = icmp.ult {s}, {s}\n", .{ c, i, n });
        try g.out.print("    branch {s}, lb{d}, lx{d}({s}, {s})\n", .{ c, k, k, acc, fa });
        try g.out.print("lb{d}:\n", .{k});
        try g.add(.i64, i);
        try g.add(.i64, acc);
        try g.add(.f64, fa);
        try g.genOps(2 + g.rng.uintLessThan(u32, 6));
        const ops = [_][]const u8{ "add", "xor", "mul", "sub" };
        const acc1 = try g.fresh();
        try g.out.print("    {s} = {s} {s}, {s}\n", .{ acc1, ops[g.rng.uintLessThan(usize, ops.len)], acc, try g.pick(.i64) });
        const fops = [_][]const u8{ "fadd", "fmul", "fmin", "fmaxnum" };
        const fa1 = try g.fresh();
        try g.out.print("    {s} = {s} {s}, {s}\n", .{ fa1, fops[g.rng.uintLessThan(usize, fops.len)], fa, try g.pick(.f64) });
        const inext = try g.fresh();
        try g.out.print("    {s} = add {s}, 1\n", .{ inext, i });
        try g.out.print("    jump l{d}({s}, {s}, {s})\n", .{ k, inext, acc1, fa1 });
        g.restore(saved);
        const ri = try g.fresh();
        const rf = try g.fresh();
        try g.out.print("lx{d}({s}: i64, {s}: f64):\n", .{ k, ri, rf });
        try g.add(.i64, ri);
        try g.add(.f64, rf);
    }

    fn memory(g: *Gen) Error!void {
        const im = try g.fresh();
        try g.out.print("    {s} = stackalloc.i64 4 [align(8)]\n", .{im});
        const fm = try g.fresh();
        try g.out.print("    {s} = stackalloc.f64 2 [align(8)]\n", .{fm});
        var slots: [6][]const u8 = undefined;
        for (0..6) |s| {
            const ix = try g.fresh();
            try g.out.print("    {s} = const.isize {d}\n", .{ ix, if (s < 4) s else s - 4 });
            const p = try g.fresh();
            try g.out.print("    {s} = ptrindex.{s} {s}, {s}\n", .{ p, if (s < 4) "i64" else "f64", if (s < 4) im else fm, ix });
            slots[s] = p;
            try g.out.print("    store {s}, {s} [align(8)]\n", .{ p, try g.pick(if (s < 4) .i64 else .f64) });
        }
        try g.genOps(1 + g.rng.uintLessThan(u32, 3));
        // Dynamic index store/load to keep addresses data-dependent.
        // The verifier rejects integer extension into `isize`, so the index is selected from
        // `const.isize` values by two data-dependent bits.
        const src = try g.pick(.i64);
        var bit: [2][]const u8 = undefined;
        for (&bit, 0..) |*b, j| {
            const m = try g.fresh();
            try g.out.print("    {s} = and {s}, {d}\n", .{ m, src, @as(u32, 1) << @intCast(j) });
            b.* = try g.fresh();
            try g.out.print("    {s} = icmp.ne {s}, 0\n", .{ b.*, m });
        }
        var cix: [4][]const u8 = undefined;
        for (&cix, 0..) |*c, j| {
            c.* = try g.fresh();
            try g.out.print("    {s} = const.isize {d}\n", .{ c.*, j });
        }
        const lo = try g.fresh();
        try g.out.print("    {s} = select {s}, {s}, {s}\n", .{ lo, bit[0], cix[1], cix[0] });
        const hi = try g.fresh();
        try g.out.print("    {s} = select {s}, {s}, {s}\n", .{ hi, bit[0], cix[3], cix[2] });
        const ix = try g.fresh();
        try g.out.print("    {s} = select {s}, {s}, {s}\n", .{ ix, bit[1], hi, lo });
        const dp = try g.fresh();
        try g.out.print("    {s} = ptrindex.i64 {s}, {s}\n", .{ dp, im, ix });
        try g.out.print("    store {s}, {s} [align(8)]\n", .{ dp, try g.pick(.i64) });
        try g.out.print("    store {s}, {s} [align(8)]\n", .{ slots[4 + g.rng.uintLessThan(usize, 2)], try g.pick(.f64) });
        for (slots, 0..) |p, s| {
            if (s < 4) {
                _ = try g.def(.i64, "load.i64 {s} [align(8)]", .{p});
            } else {
                _ = try g.def(.f64, "load.f64 {s} [align(8)]", .{p});
            }
        }
    }

    /// Folds every outer-scope value into one i64 and returns it.
    fn epilogue(g: *Gen) Error!void {
        var acc: []const u8 = try g.pick(.i64);
        for (std.enums.values(Ty)) |t| {
            const items = try g.a.dupe([]const u8, g.pool[@backingInt(t)].items);
            for (items) |v| {
                const as64: []const u8 = switch (t) {
                    .i64 => v,
                    .i32, .i16, .i8 => try g.def(.i64, "zext.i64 {s}", .{v}),
                    .f64 => try g.def(.i64, "bitcast.i64 {s}", .{v}),
                    .f32 => try g.def(.i64, "zext.i64 {s}", .{try g.def(.i32, "bitcast.i32 {s}", .{v})}),
                    .bool => try g.def(.i64, "booltoint.i64 {s}", .{v}),
                    .v4i32 => try g.def(.i64, "zext.i64 {s}", .{try g.def(.i32, "{s} {s}", .{ "reduce.xor", v })}),
                    .v2i64 => try g.def(.i64, "{s} {s}", .{ "reduce.xor", v }),
                    .v4f32 => blk: {
                        const l = try g.def(.f32, "extractlane {s}, {d}", .{ v, g.rng.uintLessThan(u32, 4) });
                        break :blk try g.def(.i64, "zext.i64 {s}", .{try g.def(.i32, "bitcast.i32 {s}", .{l})});
                    },
                    .v2f64 => try g.def(.i64, "bitcast.i64 {s}", .{try g.def(.f64, "extractlane {s}, {d}", .{ v, g.rng.uintLessThan(u32, 2) })}),
                    .v4bool, .v2bool => try g.def(.i64, "booltoint.i64 {s}", .{try g.def(.bool, "reduce.any {s}", .{v})}),
                };
                const r = try g.fresh();
                try g.out.print("    {s} = rotl {s}, 7\n", .{ r, acc });
                const x = try g.fresh();
                try g.out.print("    {s} = xor {s}, {s}\n", .{ x, r, as64 });
                acc = x;
            }
        }
        try g.out.print("    ret {s}\n", .{acc});
    }

    fn function(g: *Gen, k: u32) Error!void {
        for (&g.pool) |*p| p.clearRetainingCapacity();
        g.next = 0;
        g.label = 0;
        try g.out.print("\nfunc @fz{d}(%a: i64, %b: i64, %d: f64, %f: f32) -> i64 [cc(c), export] {{\nentry:\n", .{k});
        try g.add(.i64, "%a");
        try g.add(.i64, "%b");
        try g.add(.f64, "%d");
        try g.add(.f32, "%f");
        try g.genOps(4 + g.rng.uintLessThan(u32, 8));
        if (g.rounding_left) try g.rounding(if (g.chance(50)) .f64 else .f32);
        if (g.chance(50)) try g.memory();
        if (g.chance(50)) try g.diamond();
        try g.genOps(2 + g.rng.uintLessThan(u32, 6));
        if (g.chance(50)) try g.loop();
        try g.genOps(2 + g.rng.uintLessThan(u32, 6));
        try g.epilogue();
        try g.out.writeAll("}\n");
    }
};

/// Returns HIR text for `opts`. Deterministic for a given `opts`. Caller owns the result.
pub fn generateModule(allocator: std.mem.Allocator, opts: Options) Error![]u8 {
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    var prng = std.Random.DefaultPrng.init(opts.seed);
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    try out.writer.print("hir 0.1\nmodule @fuzz_native{s}\n", .{if (opts.vectors) " requires [simd]" else ""});
    var g: Gen = .{ .a = arena.allocator(), .rng = prng.random(), .out = &out.writer, .opts = opts, .rounding_left = opts.rounding };
    for (0..opts.funcs) |k| try g.function(@intCast(k));
    return out.toOwnedSlice();
}

pub const Input = struct { a: u64, b: u64, d: u64, f: u32 };

/// Seeded inputs mixing integer edge values, NaN payloads, signed zeros, infinities and denormals.
pub fn inputs(allocator: std.mem.Allocator, opts: Options) Error![]Input {
    var prng = std.Random.DefaultPrng.init(opts.seed ^ 0x9e3779b97f4a7c15);
    const r = prng.random();
    const in = try allocator.alloc(Input, opts.inputs);
    for (in, 0..) |*x, i| {
        x.* = .{
            .a = if (i % 3 != 2) int_specials[r.uintLessThan(usize, int_specials.len)] else r.int(u64),
            .b = if (i % 3 != 1) int_specials[r.uintLessThan(usize, int_specials.len)] else r.int(u64),
            .d = if (i % 4 != 3) f64_specials[r.uintLessThan(usize, f64_specials.len)] else r.int(u64),
            .f = if (i % 4 != 2) f32_specials[r.uintLessThan(usize, f32_specials.len)] else r.int(u32),
        };
    }
    return in;
}

/// C driver comparing the native `@fz*` functions of `src` against the reference interpreter on
/// `inputs(opts)`. Prints the first mismatch (function, inputs, got, expected) and exits 1.
pub fn driverC(allocator: std.mem.Allocator, src: []const u8, opts: Options, target: target_mod.Target) Error![]u8 {
    var ctx = context.Context.init(allocator, .{});
    defer ctx.deinit() catch {};
    var diags = diag.DiagnosticBag.init(allocator, 32);
    defer diags.deinit();
    var mod = parser.parse(&ctx, src, &diags) catch return error.ReferenceFailed;
    defer mod.deinit();
    verifier.verify(&mod, &diags, .{}) catch return error.ReferenceFailed;
    const in = try inputs(allocator, opts);
    defer allocator.free(in);

    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    try w.writeAll("#include <stdint.h>\n#include <stdio.h>\n#include <string.h>\n");
    for (0..opts.funcs) |k| try w.print("extern int64_t fz{d}(int64_t, int64_t, double, float);\n", .{k});
    try w.print("static int64_t (*const fns[{d}])(int64_t, int64_t, double, float) = {{", .{opts.funcs});
    for (0..opts.funcs) |k| try w.print("fz{d},", .{k});
    try w.print("}};\nstatic const uint64_t in_a[{d}] = {{", .{in.len});
    for (in) |x| try w.print("0x{x}ull,", .{x.a});
    try w.print("}};\nstatic const uint64_t in_b[{d}] = {{", .{in.len});
    for (in) |x| try w.print("0x{x}ull,", .{x.b});
    try w.print("}};\nstatic const uint64_t in_d[{d}] = {{", .{in.len});
    for (in) |x| try w.print("0x{x}ull,", .{x.d});
    try w.print("}};\nstatic const uint32_t in_f[{d}] = {{", .{in.len});
    for (in) |x| try w.print("0x{x}u,", .{x.f});
    try w.print("}};\nstatic const uint64_t expected[{d}][{d}] = {{\n", .{ opts.funcs, in.len });

    var name_buf: [32]u8 = undefined;
    for (0..opts.funcs) |k| {
        const fname = std.fmt.bufPrint(&name_buf, "fz{d}", .{k}) catch unreachable;
        try w.writeAll("{");
        for (in) |x| {
            var r = interp.runFunction(allocator, &mod, fname, &.{
                .{ .i64_val = x.a }, .{ .i64_val = x.b }, .{ .f64_bits = x.d }, .{ .f32_bits = x.f },
            }, .{ .target = target }) catch return error.ReferenceFailed;
            defer r.deinit();
            if (r.status != .returned) return error.ReferenceFailed;
            try w.print("0x{x}ull,", .{r.status.returned[0].i64_val});
        }
        try w.writeAll("},\n");
    }
    try w.print(
        \\}};
        \\int main(void) {{
        \\    unsigned checks = 0;
        \\    for (int k = 0; k < {d}; k++) {{
        \\        for (int i = 0; i < {d}; i++) {{
        \\            double d; float f;
        \\            memcpy(&d, &in_d[i], sizeof d);
        \\            memcpy(&f, &in_f[i], sizeof f);
        \\            uint64_t got = (uint64_t)fns[k]((int64_t)in_a[i], (int64_t)in_b[i], d, f);
        \\            checks++;
        \\            if (got != expected[k][i]) {{
        \\                printf("fuzz mismatch: fz%d input %d (a=0x%llx b=0x%llx d=0x%llx f=0x%x): got 0x%llx expected 0x%llx\n",
        \\                    k, i, (unsigned long long)in_a[i], (unsigned long long)in_b[i], (unsigned long long)in_d[i],
        \\                    (unsigned)in_f[i], (unsigned long long)got, (unsigned long long)expected[k][i]);
        \\                return 1;
        \\            }}
        \\        }}
        \\    }}
        \\    printf("fuzz_native: ok, %u checks\n", checks);
        \\    return 0;
        \\}}
        \\
    , .{ opts.funcs, in.len });
    return out.toOwnedSlice();
}

test "fuzz generator output is deterministic, verifies and runs trap-free in the interpreter" {
    const allocator = std.testing.allocator;
    for ([_]u64{ 1, 2, 0xdead_beef }) |seed| {
        for ([_]bool{ true, false }) |rounding| {
            const opts: Options = .{ .seed = seed, .funcs = 24, .rounding = rounding, .inputs = 6 };
            const src = try generateModule(allocator, opts);
            defer allocator.free(src);
            const again = try generateModule(allocator, opts);
            defer allocator.free(again);
            try std.testing.expectEqualStrings(src, again);
            try std.testing.expectEqual(rounding, std.mem.indexOf(u8, src, "ffloor") != null or
                std.mem.indexOf(u8, src, "fceil") != null or
                std.mem.indexOf(u8, src, "ftrunc") != null or
                std.mem.indexOf(u8, src, "froundeven") != null);
            const drv = driverC(allocator, src, opts, target_mod.Target.aarch64_macos) catch |err| {
                std.debug.print("seed {d} rounding {}: {s}\n--- module ---\n{s}\n", .{ seed, rounding, @errorName(err), src });
                return err;
            };
            defer allocator.free(drv);
            try std.testing.expect(std.mem.indexOf(u8, drv, "fuzz_native: ok") != null);
        }
    }
}
