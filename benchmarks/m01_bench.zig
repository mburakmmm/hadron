const std = @import("std");
const builtin = @import("builtin");
const hadron = @import("hadron");

const sample_count = 15;

const Stats = struct {
    min_ns: i96,
    median_ns: i96,
    max_ns: i96,
};

fn computeStats(samples: *[sample_count]i96) Stats {
    std.mem.sort(i96, samples, {}, std.sort.asc(i96));
    return .{
        .min_ns = samples[0],
        .median_ns = samples[sample_count / 2],
        .max_ns = samples[sample_count - 1],
    };
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    const sum_src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/sum.hir", allocator, .limited(1024 * 1024));
    defer allocator.free(sum_src);

    var parse_ns: [sample_count]i96 = undefined;
    var verify_ns: [sample_count]i96 = undefined;
    var print_ns: [sample_count]i96 = undefined;
    var interp_ns: [sample_count]i96 = undefined;
    var checksum: u64 = 0;

    for (0..sample_count) |i| {
        var ctx = hadron.context.Context.init(allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = hadron.diag.DiagnosticBag.init(allocator, 32);
        defer diags.deinit();

        const p0 = std.Io.Clock.awake.now(io);
        var mod = try hadron.hir.parser.parse(&ctx, sum_src, &diags);
        const p1 = std.Io.Clock.awake.now(io);
        defer mod.deinit();
        parse_ns[i] = p0.durationTo(p1).toNanoseconds();

        const v0 = std.Io.Clock.awake.now(io);
        try hadron.hir.verifier.verify(&mod, &diags, .{});
        const v1 = std.Io.Clock.awake.now(io);
        verify_ns[i] = v0.durationTo(v1).toNanoseconds();

        var printed: std.Io.Writer.Allocating = .init(allocator);
        defer printed.deinit();
        const pr0 = std.Io.Clock.awake.now(io);
        try hadron.hir.printer.printModule(&mod, &printed.writer);
        const pr1 = std.Io.Clock.awake.now(io);
        print_ns[i] = pr0.durationTo(pr1).toNanoseconds();
        checksum +%= printed.written().len;

        const r0 = std.Io.Clock.awake.now(io);
        var out = try hadron.interp.engine.runFunction(allocator, &mod, "sum", &.{.{ .i64_val = 1000 }}, .{});
        const r1 = std.Io.Clock.awake.now(io);
        defer out.deinit();
        interp_ns[i] = r0.durationTo(r1).toNanoseconds();

        const val = out.status.returned[0].i64_val;
        if (val != 499500) return error.BenchmarkSemanticFailure;
        checksum +%= val;
    }

    const p_stats = computeStats(&parse_ns);
    const v_stats = computeStats(&verify_ns);
    const pr_stats = computeStats(&print_ns);
    const i_stats = computeStats(&interp_ns);

    var stdout_buf: [2048]u8 = undefined;
    var stdout_fw: std.Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const w = &stdout_fw.interface;

    try w.print(
        \\{{
        \\  "milestone": "M01",
        \\  "zig_version": "{s}",
        \\  "optimize_mode": "{s}",
        \\  "arch": "{s}",
        \\  "os": "{s}",
        \\  "samples": {d},
        \\  "fixture": "tests/fixtures/sum.hir",
        \\  "checksum": {d},
        \\  "parse_ns": {{ "min": {d}, "median": {d}, "max": {d} }},
        \\  "verify_ns": {{ "min": {d}, "median": {d}, "max": {d} }},
        \\  "print_ns": {{ "min": {d}, "median": {d}, "max": {d} }},
        \\  "interp_sum_1000_ns": {{ "min": {d}, "median": {d}, "max": {d} }}
        \\}}
        \\
    ,
        .{
            builtin.zig_version_string,
            @tagName(builtin.mode),
            @tagName(builtin.cpu.arch),
            @tagName(builtin.os.tag),
            sample_count,
            checksum,
            p_stats.min_ns,
            p_stats.median_ns,
            p_stats.max_ns,
            v_stats.min_ns,
            v_stats.median_ns,
            v_stats.max_ns,
            pr_stats.min_ns,
            pr_stats.median_ns,
            pr_stats.max_ns,
            i_stats.min_ns,
            i_stats.median_ns,
            i_stats.max_ns,
        },
    );
    try w.flush();
}
