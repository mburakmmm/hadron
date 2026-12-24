//! Every opcode with every operand type it verifies with, one small function each (P6.T2). A case
//! reads its operands from constant tables, applies one operation and returns a hash of the bytes it
//! stored, so the interpreter, the expanded module and native code are compared by one number.
const std = @import("std");

pub const rows = 16;
const row_bytes = 128;

const T = struct {
    name: []const u8,
    bits: u32,
    fp: bool = false,
};
const ints = [_]T{ .{ .name = "i8", .bits = 8 }, .{ .name = "i16", .bits = 16 }, .{ .name = "i32", .bits = 32 }, .{ .name = "i64", .bits = 64 }, .{ .name = "isize", .bits = 64 }, .{ .name = "i128", .bits = 128 } };
const fps = [_]T{ .{ .name = "f16", .bits = 16, .fp = true }, .{ .name = "bf16", .bits = 16, .fp = true }, .{ .name = "f32", .bits = 32, .fp = true }, .{ .name = "f64", .bits = 64, .fp = true } };
/// Total vector widths besides the odd lane counts.
const widths = [_]u32{ 64, 128, 256, 512 };

const int2 = [_][]const u8{ "add", "sub", "mul", "and", "or", "xor", "shl", "lshr", "ashr", "rotl", "rotr", "sdiv", "udiv", "srem", "urem", "add.saturating.s", "add.saturating.u", "sub.saturating.s", "sub.saturating.u", "mul.saturating.s", "mul.saturating.u", "add.trap.s", "add.trap.u", "sub.trap.s", "sub.trap.u", "mul.trap.s", "mul.trap.u" };
const int2f = [_][]const u8{ "add.checked.s", "add.checked.u", "sub.checked.s", "sub.checked.u", "mul.checked.s", "mul.checked.u" };
const int1 = [_][]const u8{ "neg", "not", "popcnt", "clz", "ctz", "bswap", "bitrev" };
const int_cmp = [_][]const u8{ "icmp.eq", "icmp.ne", "icmp.slt", "icmp.sle", "icmp.sgt", "icmp.sge", "icmp.ult", "icmp.ule", "icmp.ugt", "icmp.uge" };
const fp2 = [_][]const u8{ "fadd", "fsub", "fmul", "fdiv", "fmin", "fmax", "fminnum", "fmaxnum", "fcopysign" };
const fp1 = [_][]const u8{ "fsqrt", "fneg", "fabs", "ffloor", "fceil", "ftrunc", "froundeven" };
const fp_cmp = [_][]const u8{ "fcmp.oeq", "fcmp.one", "fcmp.olt", "fcmp.ole", "fcmp.ogt", "fcmp.oge", "fcmp.ord", "fcmp.ueq", "fcmp.une", "fcmp.ult", "fcmp.ule", "fcmp.ugt", "fcmp.uge", "fcmp.uno" };
const fp_is = [_][]const u8{ "fisnan", "fisinf", "fisfinite", "fsignbit" };

pub const Case = struct { name: []const u8, body: []const u8 };

const Gen = struct {
    a: std.mem.Allocator,
    out: std.ArrayList(Case) = .empty,

    fn add(g: *Gen, op: []const u8, ty: []const u8, comptime fmt: []const u8, args: anytype) !void {
        const body = try std.fmt.allocPrint(g.a, fmt, args);
        try g.out.append(g.a, .{ .name = try std.fmt.allocPrint(g.a, "{s} {s}", .{ op, ty }), .body = body });
    }

    fn typed(g: *Gen, t: T, lanes: u32) !void {
        const v = lanes > 0;
        const ty = if (v) try std.fmt.allocPrint(g.a, "vec<{d}, {s}>", .{ lanes, t.name }) else t.name;
        const xy = try std.fmt.allocPrint(g.a, "    %x = load.{s} %a\n    %y = load.{s} %b\n", .{ ty, ty });
        const pick = if (v) "vselect" else "select";
        const st = "    store %o, %r\n";
        for (@as([]const []const u8, if (t.fp) &fp2 else &int2)) |op| try g.add(op, ty, "{s}    %r = {s} %x, %y\n{s}", .{ xy, op, st });
        for (@as([]const []const u8, if (t.fp) &fp1 else &int1)) |op| {
            if (t.bits == 8 and std.mem.eql(u8, op, "bswap")) continue;
            try g.add(op, ty, "{s}    %r = {s} %x\n{s}", .{ xy, op, st });
        }
        if (!t.fp) for (int2f) |op| try g.add(op, ty, "{s}    %r, %f = {s} %x, %y\n    store %o, %r\n    %z = {s} %f, %x, %y\n    store %o2, %z\n", .{ xy, op, pick });
        for (@as([]const []const u8, if (t.fp) &fp_cmp else &int_cmp)) |op| try g.add(op, ty, "{s}    %c = {s} %x, %y\n    %r = {s} %c, %x, %y\n{s}", .{ xy, op, pick, st });
        if (t.fp) {
            for (fp_is) |op| try g.add(op, ty, "{s}    %c = {s} %x\n    %r = {s} %c, %x, %y\n{s}", .{ xy, op, pick, st });
            try g.add("fma", ty, "{s}    %w = load.{s} %w0\n    %r = fma %x, %y, %w\n{s}", .{ xy, ty, st });
        }
        try g.add("select", ty, "{s}    %c = icmp.ult %i, 3\n    %r = select %c, %x, %y\n{s}", .{ xy, st });
        if (!v) return;

        const cmp = if (t.fp) "fcmp.olt" else "icmp.slt";
        const eq = if (t.fp) "fcmp.une" else "icmp.ne";
        const m = try std.fmt.allocPrint(g.a, "{s}    %m = {s} %x, %y\n", .{ xy, cmp });
        const use = "    %r = vselect %n, %x, %y\n    store %o, %r\n";
        for (@as([]const []const u8, if (t.fp) &.{ "fadd", "fmul", "fmin", "fmax" } else &.{ "add", "mul", "and", "or", "xor", "min.s", "min.u", "max.s", "max.u" })) |op| {
            const name = try std.fmt.allocPrint(g.a, "reduce.{s}", .{op});
            try g.add(name, ty, "{s}    %r = {s} %x\n{s}", .{ xy, name, st });
        }
        for ([_][]const u8{ "any", "all", "and", "or", "xor" }) |op| {
            const name = try std.fmt.allocPrint(g.a, "reduce.{s}", .{op});
            try g.add(name, ty, "{s}    %q = {s} %m\n    %r = booltoint.i32 %q\n{s}", .{ m, name, st });
        }
        try g.add("splat", ty, "    %s = load.{s} %a\n    %r = splat.{s} %s\n{s}", .{ t.name, ty, st });
        try g.add("extractlane", ty, "{s}    %r = extractlane %x, {d}\n{s}", .{ xy, lanes - 1, st });
        try g.add("extractlane variable", ty, "{s}    %r = extractlane %x, %i\n{s}", .{ xy, st });
        try g.add("insertlane", ty, "{s}    %s = load.{s} %b\n    %r = insertlane %x, %s, {d}\n{s}", .{ xy, t.name, lanes / 2, st });
        try g.add("insertlane variable", ty, "{s}    %s = load.{s} %b\n    %r = insertlane %x, %s, %i\n{s}", .{ xy, t.name, st });
        for ([_]u32{ lanes, lanes * 2, @max(1, lanes / 2) }, [_][]const u8{ "shuffle", "shuffle longer", "shuffle shorter" }) |n, name| {
            var idx: std.ArrayList(u8) = .empty;
            for (0..n) |k| try idx.print(g.a, "{s}{d}", .{ if (k == 0) "" else ", ", (3 * k + 1) % (2 * lanes) });
            try g.add(name, ty, "{s}    %r = shuffle %x, %y, [{s}]\n{s}", .{ xy, idx.items, st });
            if (n == lanes) try g.add("mask shuffle", ty, "{s}    %k = {s} %x, %y\n    %n = shuffle %m, %k, [{s}]\n{s}", .{ m, eq, idx.items, use });
        }
        try g.add("vselect", ty, "{s}    %r = vselect %m, %x, %y\n{s}", .{ m, st });
        for ([_][]const u8{ "and", "or", "xor" }) |op| try g.add(try std.fmt.allocPrint(g.a, "mask {s}", .{op}), ty, "{s}    %k = {s} %x, %y\n    %n = {s} %m, %k\n{s}", .{ m, eq, op, use });
        try g.add("mask not", ty, "{s}    %n = not %m\n{s}", .{ m, use });
        try g.add("mask extractlane", ty, "{s}    %q = extractlane %m, {d}\n    %r = booltoint.i32 %q\n{s}", .{ m, lanes - 1, st });
        try g.add("mask insertlane", ty, "{s}    %q = icmp.ult %i, 3\n    %n = insertlane %m, %q, 1\n{s}", .{ m, use });
        try g.add("mask splat", ty, "{s}    %q = icmp.ult %i, 3\n    %n = splat.vec<{d}, bool> %q\n{s}", .{ xy, lanes, use });
        try g.add("mask select", ty, "{s}    %q = icmp.ult %i, 3\n    %k = not %m\n    %n = select %q, %m, %k\n{s}", .{ m, use });
        try g.add("mask store load", ty, "{s}    store %o2, %m\n    %n = load.vec<{d}, bool> %o2\n{s}", .{ m, lanes, use });
        try g.add("block parameter", ty, "{s}    %q = icmp.ult %i, 3\n    branch %q, left(%x, %m), right(%y)\nright(%rx: {s}):\n    %k = not %m\n    jump left(%rx, %k)\nleft(%p: {s}, %pm: vec<{d}, bool>):\n    %r = vselect %pm, %p, %y\n{s}", .{ m, ty, ty, lanes, st });
        try g.add("vload.masked", ty, "{s}    %r = vload.masked.{s} %w0, %m, %x\n{s}", .{ m, ty, st });
        try g.add("vstore.masked", ty, "{s}    vstore.masked %o, %x, %m\n", .{m});
        // Displacements 0..56 taken from the operand bytes, multiples of 8; scatters overlap.
        const disp = try std.fmt.allocPrint(g.a, "{s}    %d0 = load.vec<{d}, i64> %b\n    %seven = splat.vec<{d}, i64> 56\n    %d1 = and %d0, %seven\n    store %o2, %d1\n    %d = load.vec<{d}, isize> %o2\n", .{ m, lanes, lanes, lanes });
        if (lanes <= 8) {
            try g.add("gather", ty, "{s}    %r = gather.{s} %a, %d, %m, %x\n{s}", .{ disp, ty, st });
            try g.add("scatter", ty, "{s}    scatter %o, %d, %x, %m\n", .{disp});
        }
    }

    fn convert(g: *Gen, op: []const u8, f: T, t: T) !void {
        try g.add(op, try std.fmt.allocPrint(g.a, "{s} to {s}", .{ f.name, t.name }), "    %x = load.{s} %a\n    %r = {s}.{s} %x\n    store %o, %r\n", .{ f.name, op, t.name });
        for ([_]u32{ 2, 3, 4, 8, 16 }) |n| {
            if (n * @max(f.bits, t.bits) > 512) continue;
            const from = try std.fmt.allocPrint(g.a, "vec<{d}, {s}>", .{ n, f.name });
            const to = try std.fmt.allocPrint(g.a, "vec<{d}, {s}>", .{ n, t.name });
            try g.add(op, try std.fmt.allocPrint(g.a, "{s} to {s}", .{ from, to }), "    %x = load.{s} %a\n    %r = {s}.{s} %x\n    store %o, %r\n", .{ from, op, to });
        }
    }
};

/// All cases; strings live in `arena`.
pub fn cases(arena: std.mem.Allocator) ![]const Case {
    var g: Gen = .{ .a = arena };
    for (ints ++ fps) |t| {
        try g.typed(t, 0);
        for (widths) |w| if (w / t.bits >= 2) try g.typed(t, w / t.bits);
        if (t.bits <= 64) try g.typed(t, 3);
        if (t.bits <= 32) try g.typed(t, 12);
    }
    const fixed = [_]T{ ints[0], ints[1], ints[2], ints[3], ints[5] };
    for (fixed) |f| {
        for (fixed) |t| {
            if (f.bits < t.bits) for ([_][]const u8{ "zext", "sext" }) |op| try g.convert(op, f, t);
            if (f.bits > t.bits) try g.convert("trunc", f, t);
        }
        for (fps) |t| for ([_][]const u8{ "sitofp", "uitofp" }) |op| try g.convert(op, f, t);
    }
    for (fps, 0..) |f, i| {
        for (fixed) |t| for ([_][]const u8{ "fptosi", "fptoui", "fptosi.saturating", "fptoui.saturating" }) |op| try g.convert(op, f, t);
        for (fps, 0..) |t, j| if (i != j) try g.convert(if (f.bits < t.bits) "fpext" else if (f.bits > t.bits) "fptrunc" else "fpconvert", f, t);
    }
    for (ints[0..4] ++ ints[5..]) |t| {
        try g.add("booltoint", t.name, "    %c = icmp.ult %i, 3\n    %r = booltoint.{s} %c\n    store %o, %r\n", .{t.name});
        try g.add("inttobool", t.name, "    %x = load.{s} %a\n    %c = inttobool %x\n    %r = booltoint.i32 %c\n    store %o, %r\n", .{t.name});
    }
    // Bit casts between every pair of layouts of one size.
    var layouts: std.ArrayList(struct { ty: []const u8, bits: u32 }) = .empty;
    for (ints ++ fps) |t| {
        if (std.mem.eql(u8, t.name, "isize")) continue;
        try layouts.append(arena, .{ .ty = t.name, .bits = t.bits });
        for ([_]u32{ 2, 4, 8, 16, 32 }) |n| if (n * t.bits <= 256) try layouts.append(arena, .{ .ty = try std.fmt.allocPrint(arena, "vec<{d}, {s}>", .{ n, t.name }), .bits = n * t.bits });
    }
    for (layouts.items) |f| for (layouts.items) |t| if (f.bits == t.bits)
        try g.add("bitcast", try std.fmt.allocPrint(arena, "{s} to {s}", .{ f.ty, t.ty }), "    %x = load.{s} %a\n    %r = bitcast.{s} %x\n    store %o, %r\n", .{ f.ty, t.ty });
    try g.add("addrspacecast", "ptr", "    %p = addrspacecast.ptr %a\n    %r = load.i64 %p\n    store %o, %r\n", .{});
    return g.out.items;
}

/// Row `r` of the operand tables: 16 words. Integers near the limits, small ones (shift amounts and
/// divisors that do not trap) and every class of f16, f32 and f64.
fn word(r: u32, k: u32) u64 {
    var h = (@as(u64, r) << 32 | k) *% 0x9E3779B97F4A7C15;
    h ^= h >> 29;
    h *%= 0xBF58476D1CE4E5B9;
    h ^= h >> 32;
    const small = h & 0x0707070707070707;
    return switch (r) {
        0, 1, 2 => h,
        3 => small | 0x0101010101010101,
        4 => (small & 0x0001000100010001) | 0x0002000100030001,
        5 => (small & 0x0000000300000003) | 0x0000000100000002,
        6 => (small & 7) + 1,
        7 => ([4]u64{ 0, ~@as(u64, 0), 0x7fff_ffff_ffff_ffff, 0x8000_0000_0000_0000 })[k % 4],
        8 => ([4]u64{ 0x80007fff80007fff, 0x807f807f807f807f, 0x800000007fffffff, 0x00ff00ff00ff00ff })[k % 4],
        9 => @bitCast(@as(f64, @floatFromInt(@as(i64, @intCast(h % 2001)) - 1000)) / 4), // f64 with halves
        10 => blk: { // f32 with halves
            const x: f32 = @as(f32, @floatFromInt(@as(i32, @intCast(h % 2001)) - 1000)) / 4;
            const y: f32 = @as(f32, @floatFromInt(@as(i32, @intCast((h >> 32) % 255)) - 127)) / 2;
            break :blk @as(u64, @as(u32, @bitCast(x))) << 32 | @as(u32, @bitCast(y));
        },
        11 => ([8]u64{ 0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000001, 0xfff0000000000001, 0x8000000000000000, 0x0000000000000001, 0x3fdfffffffffffff, 0xc330000000000001 })[k % 8],
        12 => ([8]u64{ 0x7f800000ff800000, 0x7fc00001ff800001, 0x8000000000000001, 0x3effffff3f000001, 0x4b000001cb000001, 0x3f800000bf800000, 0x7f7fffff00800000, 0x807fffff4f000000 })[k % 8],
        13 => ([8]u64{ 0x7c00fc007e01fd01, 0x8000000100013c00, 0xbc0038003801b800, 0x7bff040003ff83ff, 0x640063ff6400e400, 0x41004200c100c200, 0x7f80ff807fc13f80, 0xbf8000ff3f003f01 })[k % 8],
        14 => (h & 0x03ff03ff03ff03ff) | 0x3c0040004400c000, // f16 of ordinary size
        else => (h & 0x007f007f007f007f) | 0x3f80408040003f00, // bf16 of ordinary size
    };
}

/// One module with functions `h_<k>(row_a * 16 + row_b) -> hash` for `list[k]`.
pub fn module(a: std.mem.Allocator, list: []const Case, first: usize) ![]const u8 {
    var s: std.ArrayList(u8) = .empty;
    try s.appendSlice(a, "hir 0.1\nmodule @type_matrix\nrequires [simd]\n\n");
    try s.print(a, "global @table{d} : array<256, i64> [readonly, align(16)] = [", .{first});
    for (0..rows) |r| for (0..row_bytes / 8) |k| try s.print(a, "{s}{d}", .{ if (r + k == 0) "" else ", ", @as(i64, @bitCast(word(@intCast(r), @intCast(k)))) });
    try s.appendSlice(a, "]\n");
    for (list, first..) |c, k| {
        try s.print(a, "\n; {s}\nfunc @h_{d}(%sel: i64) -> i64 [cc(c), export] {{\nentry:\n", .{ c.name, k });
        try s.print(a, "    %t = addr @table{d}\n", .{first});
        try s.appendSlice(a,
            \\    %ra = lshr %sel, 4
            \\    %rb = and %sel, 15
            \\    %oa = mul %ra, 128
            \\    %ob = mul %rb, 128
            \\    %xa = trunc.isize %oa
            \\    %xb = trunc.isize %ob
            \\    %a = ptradd %t, %xa
            \\    %b = ptradd %t, %xb
            \\    %w0 = ptradd %t, 1152
            \\    %i = and %sel, 1
            \\    %buf = stackalloc.i64 24 [align(16)]
            \\
        );
        for (0..24) |j| try s.print(a, "    %z{d} = ptradd %buf, {d}\n    store %z{d}, %sel\n", .{ j, j * 8, j });
        try s.appendSlice(a, "    %o = ptradd %buf, 0\n    %o2 = ptradd %buf, 64\n");
        try s.appendSlice(a, c.body);
        for (0..24) |j| {
            try s.print(a, "    %v{d} = load.i64 %z{d}\n", .{ j, j });
            if (j == 0) try s.appendSlice(a, "    %g0 = add %v0, 0\n") else try s.print(a, "    %p{d} = mul %g{d}, 1099511628211\n    %q{d} = rotl %p{d}, 23\n    %g{d} = xor %q{d}, %v{d}\n", .{ j, j - 1, j, j, j, j, j });
        }
        try s.appendSlice(a, "    ret %g23\n}\n");
    }
    return s.items;
}

/// Row pairs worth running: equal kinds of data against each other, and all against small values.
pub const selections = [_]u8{ 0x01, 0x12, 0x03, 0x14, 0x25, 0x06, 0x70, 0x87, 0x33, 0x34, 0x45, 0x66, 0x9b, 0xb9, 0x90, 0xac, 0xca, 0xbb, 0xcd, 0xde, 0xed, 0xef, 0xfd, 0xaa };

const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const parser = @import("../hir/parser.zig");
const verifier = @import("../hir/verifier.zig");
const module_mod = @import("../hir/module.zig");
const interp = @import("../interp/interp.zig");
const target_mod = @import("../target/target.zig");
const features_mod = @import("../target/features.zig");
const expand = @import("../opt/expand.zig");
const aot = @import("aot.zig");

pub const Config = struct { name: []const u8, target: target_mod.Target, features: features_mod.TargetFeatures };

pub fn configs() [3]Config {
    const v3 = features_mod.parseCpuAndFeatures(.x86_64_linux, "x86-64-v3", null) catch unreachable;
    return .{
        .{ .name = "aarch64", .target = .aarch64_macos, .features = features_mod.TargetFeatures.baselineFor(.aarch64_macos) },
        .{ .name = "x86-64", .target = .x86_64_linux, .features = features_mod.TargetFeatures.baselineFor(.x86_64_linux) },
        .{ .name = "x86-64-v3", .target = .x86_64_linux, .features = v3 },
    };
}

/// Checks `list` on every configuration: the expanded module verifies, behaves like the original
/// one in the interpreter (results and traps) and compiles. Returns the number of failures, each
/// reported on `log` when given.
pub fn check(gpa: std.mem.Allocator, list: []const Case, sels: []const u8, log: ?*std.Io.Writer) !usize {
    var failures: usize = 0;
    for (list) |c| {
        var arena = std.heap.ArenaAllocator.init(gpa);
        defer arena.deinit();
        const src = try module(arena.allocator(), &.{c}, 0);
        var ctx = context.Context.init(gpa, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(gpa, 8);
        defer diags.deinit();
        var base = parser.parse(&ctx, src, &diags) catch {
            failures += 1;
            if (log) |w| try report(w, c, "parse", &diags);
            continue;
        };
        defer base.deinit();
        verifier.verify(&base, &diags, .{}) catch {
            failures += 1;
            if (log) |w| try report(w, c, "verify", &diags);
            continue;
        };
        for (configs()) |cfg| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const changed = try expand.run(gpa, &m, cfg.target, cfg.features);
            verifier.verify(&m, &diags, .{}) catch {
                failures += 1;
                if (log) |w| try report(w, c, cfg.name, &diags);
                break;
            };
            if (changed) for (sels) |sel| {
                const args = [_]interp.RuntimeValue{.{ .i64_val = sel }};
                var a = try interp.runFunction(gpa, &base, "h_0", &args, .{ .target = cfg.target });
                defer a.deinit();
                var b = try interp.runFunction(gpa, &m, "h_0", &args, .{ .target = cfg.target });
                defer b.deinit();
                if (sameOutcome(a.status, b.status)) continue;
                failures += 1;
                if (log) |w| try w.print("{s} ({s}) row {x}: {f}, expanded {f}\n", .{ c.name, cfg.name, sel, Shown{ .s = a.status }, Shown{ .s = b.status } });
                break;
            };
            const obj = aot.compileModuleToObjectWithOptions(gpa, cfg.target, cfg.features, &m, .{}) catch |e| {
                failures += 1;
                if (log) |w| try w.print("{s} ({s}): {t}\n", .{ c.name, cfg.name, e });
                continue;
            };
            gpa.free(obj);
        }
    }
    return failures;
}

/// A self-contained C driver for `module(list, first)`: every row against the interpreter's result.
/// Rows that trap must raise a signal; Windows skips them.
pub fn driverC(gpa: std.mem.Allocator, list: []const Case, first: usize, sels: []const u8) ![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    const w = &out.writer;
    try w.writeAll(
        \\#define _GNU_SOURCE
        \\#include <setjmp.h>
        \\#include <signal.h>
        \\#include <stdint.h>
        \\#include <stdio.h>
        \\typedef uint64_t U;
        \\
    );
    try w.print("static const unsigned char sels[] = {{", .{});
    for (sels) |x| try w.print("{d},", .{x});
    try w.writeAll("};\n");
    for (0..list.len) |k| try w.print("U h_{d}(U);\n", .{first + k});
    try w.print("static const struct {{ const char *name; U (*f)(U); unsigned traps; U want[{d}]; }} t[] = {{\n", .{sels.len});
    std.debug.assert(sels.len <= 32);
    for (list, 0..) |c, k| {
        const src = try module(arena, &.{c}, 0);
        var ctx = context.Context.init(gpa, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(gpa, 8);
        defer diags.deinit();
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        var traps: u32 = 0;
        var want: [32]u64 = @splat(0);
        for (sels, 0..) |sel, j| {
            var r = try interp.runFunction(gpa, &m, "h_0", &.{.{ .i64_val = sel }}, .{ .target = .x86_64_linux });
            defer r.deinit();
            switch (r.status) {
                .returned => |v| want[j] = v[0].i64_val,
                .trapped => traps |= @as(u32, 1) << @intCast(j),
                else => return error.InterpreterCannotRunCase,
            }
        }
        try w.print("{{\"{s}\",h_{d},0x{x},{{", .{ c.name, first + k, traps });
        for (want[0..sels.len]) |v| try w.print("0x{x},", .{v});
        try w.writeAll("}},\n");
        _ = arena_state.reset(.retain_capacity);
    }
    try w.writeAll(
        \\};
        \\#ifndef _WIN32
        \\static sigjmp_buf jb;
        \\static volatile int sig;
        \\static void on_sig(int s) { sig = s; siglongjmp(jb, 1); }
        \\#endif
        \\int main(void) {
        \\  int bad = 0;
        \\#ifndef _WIN32
        \\  struct sigaction sa = {0}, old[5];
        \\  static const int sigs[5] = {SIGILL, SIGTRAP, SIGFPE, SIGSEGV, SIGBUS};
        \\  sa.sa_handler = on_sig;
        \\  for (int i = 0; i < 5; i++) sigaction(sigs[i], &sa, &old[i]);
        \\#endif
        \\  for (unsigned k = 0; k < sizeof t / sizeof *t; k++)
        \\    for (unsigned j = 0; j < sizeof sels; j++) {
        \\      int trap = t[k].traps >> j & 1;
        \\      volatile int got_trap = 0;
        \\      volatile U got = 0;
        \\#ifdef _WIN32
        \\      if (trap) continue;
        \\      got = t[k].f(sels[j]);
        \\#else
        \\      sig = 0;
        \\      if (sigsetjmp(jb, 1) == 0) got = t[k].f(sels[j]);
        \\      else got_trap = 1;
        \\      if (got_trap && (sig == SIGSEGV || sig == SIGBUS)) trap = 0;
        \\#endif
        \\      if (got_trap != trap || (!trap && got != t[k].want[j])) {
        \\        if (bad++ < 40)
        \\          printf("%s row %02x: got %s%016llx want %s%016llx\n", t[k].name, sels[j], got_trap ? "trap " : "",
        \\                 (unsigned long long)got, t[k].traps >> j & 1 ? "trap " : "", (unsigned long long)t[k].want[j]);
        \\        break;
        \\      }
        \\    }
        \\#ifndef _WIN32
        \\  for (int i = 0; i < 5; i++) sigaction(sigs[i], &old[i], 0);
        \\#endif
        \\  if (bad) printf("type matrix: %d functions differ\n", bad);
        \\  return bad != 0;
        \\}
        \\
    );
    return out.toOwnedSlice();
}

fn report(w: *std.Io.Writer, c: Case, stage: []const u8, diags: *diag.DiagnosticBag) !void {
    try w.print("{s} ({s}):", .{ c.name, stage });
    for (diags.items.items) |d| try w.print(" {s}", .{d.message});
    try w.writeAll("\n");
}

fn sameOutcome(a: interp.ExecStatus, b: interp.ExecStatus) bool {
    return switch (a) {
        .returned => |x| b == .returned and x[0].i64_val == b.returned[0].i64_val,
        .trapped => |x| b == .trapped and std.mem.eql(u8, x, b.trapped),
        else => false,
    };
}

const Shown = struct {
    s: interp.ExecStatus,
    pub fn format(self: Shown, w: *std.Io.Writer) std.Io.Writer.Error!void {
        switch (self.s) {
            .returned => |x| try w.print("{x}", .{@as(u64, @bitCast(x[0].i64_val))}),
            .trapped => |x| try w.print("trap {s}", .{x}),
            .unsupported => |x| try w.print("unsupported {s}", .{x}),
            .memory_violation => |x| try w.print("violation {t}", .{x}),
            .resource_limit => |x| try w.print("limit {t}", .{x}),
        }
    }
};

test "P6.T2 a sample of all opcode and type pairs behaves the same after expansion and compiles" {
    // `zig build xcheck-matrix` runs all of them natively; a prime step visits every operation here.
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const all = try cases(arena.allocator());
    try std.testing.expect(all.len > 5000);
    var log: std.Io.Writer.Allocating = .init(gpa);
    defer log.deinit();
    var failures: usize = 0;
    var k: usize = 0;
    while (k < all.len) : (k += 53) failures += try check(gpa, all[k .. k + 1], &.{ 0x01, 0x33, 0xac, 0xde }, &log.writer);
    if (failures != 0) std.debug.print("{s}", .{log.written()});
    try std.testing.expectEqual(0, failures);
}

test "P6.T2 fma without a fused instruction rounds once" {
    const gpa = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%x: f64, %y: f64, %z: f64) -> f64 {
        \\entry:
        \\    %r = fma %x, %y, %z
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(gpa, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(gpa, 8);
    defer diags.deinit();
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    const target: target_mod.Target = .x86_64_linux;
    try std.testing.expect(try expand.run(gpa, &m, target, features_mod.TargetFeatures.baselineFor(target)));
    try verifier.verify(&m, &diags, .{});
    const inf = std.math.inf(f64);
    const rows3 = [_][3]f64{
        .{ 0x1.fp1000, 0x1p500, -inf }, // the product alone overflows
        .{ 0x1.fp1000, 0x1p500, inf },
        .{ 0x1.fp1000, 0x1p500, -1 },
        .{ inf, 1, -inf },
        .{ 0x1.0000000000001p0, 0x1.0000000000001p0, -0x1.0000000000002p0 },
        .{ 0x1.0000000000001p0, 0x1.fffffffffffffp-1, -1 },
        .{ 0x1p-600, 0x1p-600, 1 },
        .{ -0x1p-600, 0x1p-600, 1 },
        .{ -0x1p-600, 0x1p-600, 0x1p-1022 },
        .{ 0x1.8p-537, 0x1p-537, 0x1p-1074 },
        .{ 3, 5, -15 },
        .{ -0.0, 5, 0.0 },
        .{ -0.0, 5, -0.0 },
        .{ 0x1.fffffffffffffp1023, 1, 0x1p970 },
        .{ 0x1.fffffffffffffp1023, 1, 0x1.fffffffffffffp969 },
    };
    for (rows3) |v| {
        var args: [3]interp.RuntimeValue = undefined;
        for (&args, v) |*o, x| o.* = .{ .f64_bits = @bitCast(x) };
        var r = try interp.runFunction(gpa, &m, "f", &args, .{ .target = target });
        defer r.deinit();
        const want = @mulAdd(f64, v[0], v[1], v[2]);
        const got: f64 = @bitCast(r.status.returned[0].f64_bits);
        if (std.math.isNan(want)) try std.testing.expect(std.math.isNan(got)) else try std.testing.expectEqual(@as(u64, @bitCast(want)), @as(u64, @bitCast(got)));
    }
}
