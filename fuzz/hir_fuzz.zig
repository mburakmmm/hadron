const std = @import("std");
const hadron = @import("hadron");

fn runParserCase(allocator: std.mem.Allocator, bytes: []const u8) !void {
    var ctx = hadron.context.Context.init(allocator, .{
        .max_input_bytes = 64 * 1024,
        .max_nesting_depth = 32,
        .max_diagnostics = 16,
    });
    defer ctx.deinit() catch unreachable;

    var diags = hadron.diag.DiagnosticBag.init(allocator, 16);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, bytes, &diags) catch return;
    defer mod.deinit();

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    hadron.hir.printer.printModule(&mod, &out.writer) catch {};
    hadron.hir.verifier.verify(&mod, &diags, .{}) catch {};
}

fn buildGeneratedScalarProgram(
    allocator: std.mem.Allocator,
    op_choice: u8,
    a: i32,
    b: i32,
) !struct { src: []u8, expected: u32 } {
    const u_a: u32 = @bitCast(a);
    const u_b: u32 = @bitCast(b);
    const sa: i32 = a;
    const sb: i32 = b;

    const op_name: []const u8, const expected: u32 = switch (op_choice % 10) {
        0 => .{ "add", u_a +% u_b },
        1 => .{ "sub", u_a -% u_b },
        2 => .{ "mul", u_a *% u_b },
        3 => .{ "and", u_a & u_b },
        4 => .{ "or", u_a | u_b },
        5 => .{ "xor", u_a ^ u_b },
        6 => .{ "rotl", std.math.rotl(u32, u_a, u_b % 32) },
        7 => .{ "rotr", std.math.rotr(u32, u_a, u_b % 32) },
        8 => .{ "add.saturating.s", @as(u32, @bitCast(sa +| sb)) },
        9 => .{ "sub.saturating.u", u_a -| u_b },
        else => unreachable,
    };

    const src = try std.fmt.allocPrint(
        allocator,
        \\hir 0.1
        \\module @fuzz_diff
        \\func @f(%x: i32, %y: i32) -> i32 {{
        \\entry:
        \\    %r = {s} %x, %y
        \\    %cmp = icmp.slt %r, %x
        \\    %s = select %cmp, %r, %r
        \\    ret %s
        \\}}
        \\
    ,
        .{op_name},
    );
    return .{ .src = src, .expected = expected };
}

test "seeded parser fuzz 1000 cases" {
    const seed_corpus = [_][]const u8{
        "hir 0.1\nmodule @a\nfunc @f() -> void {\nentry:\n ret\n}\n",
        "hir 0.1\nmodule @b\ntype @T = struct<i32, i64>\nglobal @g: i32 = 1\n",
        "hir 0.2\nmodule @bad\n",
        "hir 0.1\nmodule @m requires [simd]\n",
    };

    var prng = std.Random.DefaultPrng.init(0x4841_4452_4f4e_0001);
    const rng = prng.random();
    var buf: [256]u8 = undefined;

    var i: usize = 0;
    while (i < 1000) : (i += 1) {
        const base = seed_corpus[i % seed_corpus.len];
        const len = @min(buf.len, rng.intRangeAtMost(usize, 0, base.len + 32));
        for (0..len) |j| {
            if (j < base.len and rng.uintLessThan(u8, 4) != 0) {
                buf[j] = base[j];
            } else {
                buf[j] = rng.int(u8);
            }
        }
        try runParserCase(std.testing.allocator, buf[0..len]);
    }
}

test "seeded verifier and round-trip fuzz 1000 cases" {
    var prng = std.Random.DefaultPrng.init(0x4841_4452_4f4e_0002);
    const rng = prng.random();

    var i: usize = 0;
    while (i < 1000) : (i += 1) {
        const op_a = if (rng.boolean()) "%x" else "%y";
        const op_b = if (rng.boolean()) "%y" else "1";
        const term = switch (rng.uintLessThan(u8, 4)) {
            0 => "ret %r",
            1 => "jump exit(%r)",
            2 => "jump missing",
            else => "ret %undef",
        };
        const src = try std.fmt.allocPrint(
            std.testing.allocator,
            \\hir 0.1
            \\module @fuzz_ver
            \\func @f(%x: i32, %y: i32) -> i32 {{
            \\entry:
            \\    %r = add {s}, {s}
            \\    {s}
            \\exit(%v: i32):
            \\    ret %v
            \\}}
            \\
        ,
            .{ op_a, op_b, term },
        );
        defer std.testing.allocator.free(src);
        try runParserCase(std.testing.allocator, src);
    }
}

test "seeded interpreter differential fuzz 1000 cases" {
    var prng = std.Random.DefaultPrng.init(0x4841_4452_4f4e_0003);
    const rng = prng.random();

    var i: usize = 0;
    while (i < 1000) : (i += 1) {
        const op_choice = rng.int(u8);
        const a = rng.int(i32);
        const b = rng.int(i32);
        const prog = try buildGeneratedScalarProgram(std.testing.allocator, op_choice, a, b);
        defer std.testing.allocator.free(prog.src);

        var ctx = hadron.context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = hadron.diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();

        var mod = try hadron.hir.parser.parse(&ctx, prog.src, &diags);
        defer mod.deinit();
        try hadron.hir.verifier.verify(&mod, &diags, .{});

        var out = try hadron.interp.engine.runFunction(
            std.testing.allocator,
            &mod,
            "f",
            &.{ .{ .i32_val = @bitCast(a) }, .{ .i32_val = @bitCast(b) } },
            .{},
        );
        defer out.deinit();
        try std.testing.expectEqual(prog.expected, out.status.returned[0].i32_val);
    }
}

fn fuzzParserOne(_: void, smith: *std.testing.Smith) !void {
    var buf: [512]u8 = undefined;
    const len = smith.valueRangeAtMost(u16, 0, @intCast(buf.len));
    smith.bytes(buf[0..len]);
    try runParserCase(std.testing.allocator, buf[0..len]);
}

test "fuzz parser pipeline" {
    try std.testing.fuzz({}, fuzzParserOne, .{});
}

fn fuzzInterpOne(_: void, smith: *std.testing.Smith) !void {
    const op_choice = smith.value(u8);
    const a = smith.value(i32);
    const b = smith.value(i32);
    const prog = try buildGeneratedScalarProgram(std.testing.allocator, op_choice, a, b);
    defer std.testing.allocator.free(prog.src);

    var ctx = hadron.context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = hadron.diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try hadron.hir.parser.parse(&ctx, prog.src, &diags);
    defer mod.deinit();
    try hadron.hir.verifier.verify(&mod, &diags, .{});

    var out = try hadron.interp.engine.runFunction(
        std.testing.allocator,
        &mod,
        "f",
        &.{ .{ .i32_val = @bitCast(a) }, .{ .i32_val = @bitCast(b) } },
        .{},
    );
    defer out.deinit();
    try std.testing.expectEqual(prog.expected, out.status.returned[0].i32_val);
}

test "fuzz interpreter differential" {
    try std.testing.fuzz({}, fuzzInterpOne, .{});
}
