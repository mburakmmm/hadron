//! Cross-execution support: native objects of shared fixtures plus a C driver whose expected
//! values come from the reference interpreter. Used by the in-tree native test on the host and by
//! `zig build xcheck` to produce artifacts for execution on other hosts (cross-emission alone is
//! not cross-execution).
const std = @import("std");
const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const module_mod = @import("../hir/module.zig");
const parser = @import("../hir/parser.zig");
const verifier = @import("../hir/verifier.zig");
const interp = @import("../interp/interp.zig");
const target_mod = @import("../target/target.zig");
const vectorize = @import("../opt/vectorize.zig");

pub const Error = error{ ReferenceFailed, OutOfMemory } || std.Io.Writer.Error;

/// C driver for `vectorize.fixture_src`: checks `drive_int`, `drive_fp`, `local_dot` and
/// `drive_wide` for n = 0..37 (and 7 pointer-overlap offsets) against interpreter results for
/// `target`. Exit 0 on success, 1..4 identify the failing kernel. Caller owns the result.
pub fn vectorFixtureDriverC(allocator: std.mem.Allocator, target: target_mod.Target) Error![]u8 {
    var ctx = context.Context.init(allocator, .{});
    defer ctx.deinit() catch {};
    var diags = diag.DiagnosticBag.init(allocator, 32);
    defer diags.deinit();
    var base = parser.parse(&ctx, vectorize.fixture_src, &diags) catch return error.ReferenceFailed;
    defer base.deinit();
    verifier.verify(&base, &diags, .{}) catch return error.ReferenceFailed;

    const ns = 38;
    const ovls = [_]i64{ 0, 1, 2, 3, 4, 5, 9 };
    var exp_int: [ns][ovls.len]i32 = undefined;
    var exp_fp: [ns][ovls.len]i32 = undefined;
    var exp_dot: [ns]i32 = undefined;
    var exp_wide: [ns]i32 = undefined;
    for (0..ns) |ni| {
        const n: i64 = @intCast(ni);
        for (ovls, 0..) |ovl, oi| {
            exp_int[ni][oi] = try runI32(allocator, &base, "drive_int", &.{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 0x9E3779B1 }, .{ .isize_val = @bitCast(ovl) } }, target);
            exp_fp[ni][oi] = try runI32(allocator, &base, "drive_fp", &.{ .{ .isize_val = @bitCast(n) }, .{ .isize_val = @bitCast(ovl) } }, target);
        }
        exp_dot[ni] = try runI32(allocator, &base, "local_dot", &.{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 12345 } }, target);
        exp_wide[ni] = try runI32(allocator, &base, "drive_wide", &.{.{ .isize_val = @bitCast(n) }}, target);
    }

    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    try w.writeAll(
        \\#include <stdint.h>
        \\#include <stdio.h>
        \\extern int32_t drive_int(intptr_t n, int32_t seed, intptr_t ovl);
        \\extern int32_t drive_fp(intptr_t n, intptr_t ovl);
        \\extern int32_t local_dot(intptr_t n, int32_t seed);
        \\extern int32_t drive_wide(intptr_t n);
        \\static const int32_t exp_int[38][7] = {
    );
    for (exp_int) |row| {
        try w.writeAll("{");
        for (row) |v| try w.print("{d},", .{v});
        try w.writeAll("},");
    }
    try w.writeAll("};\nstatic const int32_t exp_fp[38][7] = {");
    for (exp_fp) |row| {
        try w.writeAll("{");
        for (row) |v| try w.print("{d},", .{v});
        try w.writeAll("},");
    }
    try w.writeAll("};\nstatic const int32_t exp_dot[38] = {");
    for (exp_dot) |v| try w.print("{d},", .{v});
    try w.writeAll("};\nstatic const int32_t exp_wide[38] = {");
    for (exp_wide) |v| try w.print("{d},", .{v});
    try w.writeAll(
        \\};
        \\static const intptr_t ovls[7] = {0, 1, 2, 3, 4, 5, 9};
        \\int main(void) {
        \\    for (int n = 0; n < 38; n++) {
        \\        for (int o = 0; o < 7; o++) {
        \\            int32_t gi = drive_int(n, (int32_t)0x9E3779B1u, ovls[o]);
        \\            if (gi != exp_int[n][o]) { printf("int n=%d ovl=%ld got=%d exp=%d\n", n, (long)ovls[o], gi, exp_int[n][o]); return 1; }
        \\            int32_t gf = drive_fp(n, ovls[o]);
        \\            if (gf != exp_fp[n][o]) { printf("fp n=%d ovl=%ld got=%d exp=%d\n", n, (long)ovls[o], gf, exp_fp[n][o]); return 2; }
        \\        }
        \\        int32_t gd = local_dot(n, 12345);
        \\        if (gd != exp_dot[n]) { printf("dot n=%d got=%d exp=%d\n", n, gd, exp_dot[n]); return 3; }
        \\        int32_t gw = drive_wide(n);
        \\        if (gw != exp_wide[n]) { printf("wide n=%d got=%d exp=%d\n", n, gw, exp_wide[n]); return 4; }
        \\    }
        \\    printf("vec_fixture: ok\n");
        \\    return 0;
        \\}
        \\
    );
    return out.toOwnedSlice();
}

fn runI32(allocator: std.mem.Allocator, mod: *const module_mod.Module, name: []const u8, args: []const interp.RuntimeValue, target: target_mod.Target) Error!i32 {
    var r = interp.runFunction(allocator, mod, name, args, .{ .target = target }) catch return error.ReferenceFailed;
    defer r.deinit();
    if (r.status != .returned) return error.ReferenceFailed;
    return @bitCast(r.status.returned[0].i32_val);
}
