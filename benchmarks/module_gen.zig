//! M05P/P6.0b second tier and P5.4: structured large-module generator (benchmark tooling, not part
//! of libhadron). Deterministic for a given seed and function count; used for compile-time,
//! peak-heap and determinism scaling at 100 / 1 k / 10 k functions and for cross-level
//! differential execution (`bench-scale`). Never a runtime-performance target.
//!
//! Every function `@f<k>(%p: ptr, %n: isize, %x: i64) -> i64` returns `%x` when `%n == 0`;
//! otherwise it calls `@f<k-1>` (k > 0) and up to one more earlier function (within 16) with
//! `%n >> 1`, then runs a loop over `[0, n)` that loads and stores `p[i & 63]` (a 64-word buffer),
//! with seed-chosen wrapping integer operations and a data-dependent diamond merged through a
//! block parameter. Halving `%n` bounds every call tree to depth log2(n) + 1. Every fourth function
//! and `@entry` (which calls the last eight) use the C ABI and are exported, the rest are internal,
//! so all functions stay reachable. No operation traps for any input: shifts and rotates use
//! literal amounts below the width, there is no division.

const std = @import("std");

pub const Options = struct {
    seed: u64,
    funcs: u32,
};

const bin_ops = [_][]const u8{ "add", "sub", "mul", "xor", "and", "or" };
const preds = [_][]const u8{ "slt", "ult", "sgt", "ugt", "eq", "ne" };

/// Writes the module text; the caller owns the returned slice.
pub fn generate(allocator: std.mem.Allocator, opts: Options) ![]u8 {
    if (opts.funcs == 0) return error.InvalidArgument;
    var prng = std.Random.DefaultPrng.init(opts.seed);
    const rng = prng.random();
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    try w.print("hir 0.1\nmodule @scale_s{d}_f{d}\n", .{ opts.seed, opts.funcs });
    for (0..opts.funcs) |ku| {
        const k: u32 = @intCast(ku);
        const exported = k % 4 == 0;
        try w.print("\nfunc @f{d}(%p: ptr, %n: isize, %x: i64) -> i64{s} {{\n", .{ k, if (exported) " [cc(c), export]" else "" });
        try w.writeAll("entry:\n    %z = icmp.eq %n, 0\n    branch %z, base, go\nbase:\n    ret %x\ngo:\n    %n1 = lshr %n, 1\n");
        // Calls: the previous function always (reachability), plus one earlier within 16.
        var acc: []const u8 = "%x";
        if (k > 0) {
            try w.print("    %c0 = call @f{d}(%p, %n1, %x)\n", .{k - 1});
            acc = "%c0";
            if (k > 1 and rng.boolean()) {
                const back = 2 + rng.uintLessThan(u32, @min(k - 1, 15));
                const callee = k - @min(back, k);
                try w.print("    %c1a = rotl %x, {d}\n    %c1 = call @f{d}(%p, %n1, %c1a)\n    %c2 = xor %c0, %c1\n", .{ 1 + rng.uintLessThan(u32, 63), callee });
                acc = "%c2";
            }
        }
        try w.print("    jump lp(0, {s})\n", .{acc});
        try w.writeAll("lp(%i: isize, %acc: i64):\n    %more = icmp.slt %i, %n\n    branch %more, body, done\nbody:\n");
        try w.writeAll("    %m = and %i, 63\n    %q = ptrindex.i64 %p, %m\n    %v = load.i64 %q [align(8)]\n    %iw = sext.i64 %i\n");
        try w.print("    %t1 = {s} %acc, %v\n", .{bin_ops[rng.uintLessThan(usize, bin_ops.len)]});
        try w.print("    %t2 = {s} %t1, {d}\n", .{ bin_ops[rng.uintLessThan(usize, bin_ops.len)], rng.int(u32) | 1 });
        try w.print("    %t3 = rotl %t2, {d}\n", .{1 + rng.uintLessThan(u32, 63)});
        try w.print("    %cnd = icmp.{s} %t3, {d}\n", .{ preds[rng.uintLessThan(usize, preds.len)], rng.int(u32) });
        try w.writeAll("    branch %cnd, th, el\nth:\n");
        try w.print("    %a1 = {s} %t3, %v\n    %a2 = lshr %a1, {d}\n    %a3 = xor %a1, %a2\n    jump mg(%a3)\n", .{ bin_ops[rng.uintLessThan(usize, bin_ops.len)], 1 + rng.uintLessThan(u32, 63) });
        try w.print("el:\n    %b1 = mul %t3, {d}\n    %b2 = add %b1, %iw\n    jump mg(%b2)\n", .{rng.int(u32) | 1});
        try w.writeAll("mg(%r: i64):\n    store %q, %r [align(8)]\n    %i1 = add %i, 1\n    jump lp(%i1, %r)\ndone:\n");
        try w.print("    %fin = {s} %acc, {d}\n    ret %fin\n}}\n", .{ bin_ops[rng.uintLessThan(usize, 4)], rng.int(u32) });
    }
    // Entry: fold the last eight functions.
    try w.writeAll("\nfunc @entry(%p: ptr, %n: isize, %x: i64) -> i64 [cc(c), export] {\nentry:\n");
    const first = if (opts.funcs > 8) opts.funcs - 8 else 0;
    var prev: []const u8 = "%x";
    var buf: [32]u8 = undefined;
    var j: u32 = first;
    while (j < opts.funcs) : (j += 1) {
        try w.print("    %e{d} = call @f{d}(%p, %n, {s})\n", .{ j, j, prev });
        prev = try std.fmt.bufPrint(&buf, "%e{d}", .{j});
    }
    try w.print("    ret {s}\n}}\n", .{prev});
    return out.toOwnedSlice();
}

/// C driver for differential execution: calls `entry` on a deterministic 64-word buffer and
/// prints the result and a buffer checksum.
pub const driver_c =
    \\#include <stdint.h>
    \\#include <stdio.h>
    \\uint64_t entry(uint64_t *p, intptr_t n, uint64_t x);
    \\int main(void) {
    \\    static uint64_t buf[64];
    \\    uint64_t s = 0x5343414c45ull;
    \\    for (int i = 0; i < 64; i++) { s = s * 6364136223846793005ull + 1442695040888963407ull; buf[i] = s; }
    \\    uint64_t r = entry(buf, 64, 0x1234);
    \\    uint64_t h = 0;
    \\    for (int i = 0; i < 64; i++) h = (h ^ buf[i]) * 0x100000001b3ull;
    \\    printf("%016llx %016llx\n", (unsigned long long)r, (unsigned long long)h);
    \\    return 0;
    \\}
    \\
;

const testing = std.testing;

test "P6.0b module_gen: deterministic, distinct per seed, verifies" {
    const hadron = @import("hadron");
    const a = try generate(testing.allocator, .{ .seed = 1, .funcs = 100 });
    defer testing.allocator.free(a);
    const b = try generate(testing.allocator, .{ .seed = 1, .funcs = 100 });
    defer testing.allocator.free(b);
    const c = try generate(testing.allocator, .{ .seed = 2, .funcs = 100 });
    defer testing.allocator.free(c);
    try testing.expectEqualStrings(a, b);
    try testing.expect(!std.mem.eql(u8, a, c));
    try testing.expectEqual(@as(usize, 101), std.mem.count(u8, a, "\nfunc @"));
    var ctx = hadron.context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch {};
    var diags = hadron.diag.DiagnosticBag.init(testing.allocator, 16);
    defer diags.deinit();
    var mod = try hadron.hir.parser.parse(&ctx, a, &diags);
    defer mod.deinit();
    try hadron.hir.verifier.verify(&mod, &diags, .{});
    try testing.expectError(error.InvalidArgument, generate(testing.allocator, .{ .seed = 1, .funcs = 0 }));
}
