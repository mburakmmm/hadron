const std = @import("std");
const builtin = @import("builtin");
const target_mod = @import("../target/target.zig");

pub const LinkOptions = struct {
    target: target_mod.Target,
    linker_exe: ?[]const u8 = null,
    sysroot: ?[]const u8 = null,
    extra_args: []const []const u8 = &.{},
    output_path: []const u8,
    object_paths: []const []const u8,
};

pub const LinkOutcome = struct {
    allocator: std.mem.Allocator,
    ok: bool,
    exit_code: u8,
    argv: [][]u8,
    stdout: []u8,
    stderr: []u8,

    pub fn deinit(self: *LinkOutcome) void {
        for (self.argv) |a| self.allocator.free(a);
        self.allocator.free(self.argv);
        self.allocator.free(self.stdout);
        self.allocator.free(self.stderr);
    }
};

pub const LinkError = error{
    UnsupportedCrossLink,
    MissingInputs,
    LinkerNotFound,
    OutOfMemory,
};

fn isNativeHostTarget(target: target_mod.Target) bool {
    const host_ok = switch (builtin.cpu.arch) {
        .aarch64 => switch (builtin.os.tag) {
            .macos => target.os == .macos and target.arch == .aarch64,
            .linux => target.os == .linux and target.arch == .aarch64,
            else => false,
        },
        .x86_64 => builtin.os.tag == .linux and target.os == .linux and target.arch == .x86_64,
        else => false,
    };
    return host_ok;
}

fn linkerBasenameIsMsvcLink(linker_path: []const u8) bool {
    const slash = std.mem.lastIndexOfAny(u8, linker_path, "/\\");
    const base = if (slash) |idx| linker_path[idx + 1 ..] else linker_path;
    return std.mem.eql(u8, base, "link.exe") or std.mem.eql(u8, base, "lld-link.exe") or std.mem.eql(u8, base, "lld-link");
}

/// Builds the exact direct process argv for the configured platform linker without shell interpolation.
pub fn buildLinkArgv(allocator: std.mem.Allocator, opts: LinkOptions) LinkError![][]u8 {
    if (opts.object_paths.len == 0 or opts.output_path.len == 0) {
        return error.MissingInputs;
    }

    const linker_path: []const u8 = if (opts.linker_exe) |explicit|
        explicit
    else if (isNativeHostTarget(opts.target))
        "/usr/bin/cc"
    else
        return error.UnsupportedCrossLink;

    var argv: std.ArrayList([]u8) = .empty;
    errdefer {
        for (argv.items) |a| allocator.free(a);
        argv.deinit(allocator);
    }

    try argv.append(allocator, try allocator.dupe(u8, linker_path));
    if (opts.sysroot) |sr| {
        switch (opts.target.os) {
            .macos => {
                try argv.append(allocator, try allocator.dupe(u8, "-isysroot"));
                try argv.append(allocator, try allocator.dupe(u8, sr));
            },
            .linux => {
                try argv.append(allocator, try std.fmt.allocPrint(allocator, "--sysroot={s}", .{sr}));
            },
            .windows => {
                if (linkerBasenameIsMsvcLink(linker_path)) {
                    try argv.append(allocator, try std.fmt.allocPrint(allocator, "/LIBPATH:{s}", .{sr}));
                } else {
                    try argv.append(allocator, try std.fmt.allocPrint(allocator, "--sysroot={s}", .{sr}));
                }
            },
        }
    }
    for (opts.object_paths) |obj_p| {
        try argv.append(allocator, try allocator.dupe(u8, obj_p));
    }
    if (opts.target.os == .windows and linkerBasenameIsMsvcLink(linker_path)) {
        try argv.append(allocator, try std.fmt.allocPrint(allocator, "/OUT:{s}", .{opts.output_path}));
    } else {
        try argv.append(allocator, try allocator.dupe(u8, "-o"));
        try argv.append(allocator, try allocator.dupe(u8, opts.output_path));
    }
    for (opts.extra_args) |extra| {
        try argv.append(allocator, try allocator.dupe(u8, extra));
    }

    return argv.toOwnedSlice(allocator);
}

/// Invokes the configured platform linker directly without shell interpolation and returns
/// inspectable argv, exit code, stdout, and stderr.
pub fn linkExecutable(allocator: std.mem.Allocator, io: std.Io, opts: LinkOptions) !LinkOutcome {
    const argv = try buildLinkArgv(allocator, opts);
    errdefer {
        for (argv) |a| allocator.free(a);
        allocator.free(argv);
    }

    const run_res = std.process.run(allocator, io, .{
        .argv = argv,
    }) catch |err| switch (err) {
        error.FileNotFound => return error.LinkerNotFound,
        error.OutOfMemory => return error.OutOfMemory,
        else => return err,
    };

    const code: u8 = switch (run_res.term) {
        .exited => |c| c,
        else => 1,
    };
    return .{
        .allocator = allocator,
        .ok = (run_res.term == .exited and code == 0),
        .exit_code = code,
        .argv = argv,
        .stdout = run_res.stdout,
        .stderr = run_res.stderr,
    };
}

test "platform link argv construction, cross-target rejection, and missing linker error" {
    const argv = try buildLinkArgv(std.testing.allocator, .{
        .target = target_mod.Target.aarch64_macos,
        .linker_exe = "/usr/bin/cc",
        .sysroot = "/Library/SDK",
        .object_paths = &.{ "a.o", "b.o" },
        .output_path = "app",
        .extra_args = &.{"-lm"},
    });
    defer {
        for (argv) |a| std.testing.allocator.free(a);
        std.testing.allocator.free(argv);
    }
    try std.testing.expectEqualStrings("/usr/bin/cc", argv[0]);
    try std.testing.expectEqualStrings("-isysroot", argv[1]);
    try std.testing.expectEqualStrings("/Library/SDK", argv[2]);
    try std.testing.expectEqualStrings("a.o", argv[3]);
    try std.testing.expectEqualStrings("b.o", argv[4]);
    try std.testing.expectEqualStrings("-o", argv[5]);
    try std.testing.expectEqualStrings("app", argv[6]);
    try std.testing.expectEqualStrings("-lm", argv[7]);

    // Never silently discover host linker for an unrelated cross target.
    try std.testing.expectError(
        error.UnsupportedCrossLink,
        buildLinkArgv(std.testing.allocator, .{
            .target = target_mod.Target.x86_64_windows,
            .object_paths = &.{"a.obj"},
            .output_path = "app.exe",
        }),
    );

    // Target-specific sysroot formatting for Linux (`--sysroot=`) and Windows (`/LIBPATH:`).
    const lin_argv = try buildLinkArgv(std.testing.allocator, .{
        .target = target_mod.Target.x86_64_linux,
        .linker_exe = "x86_64-linux-gnu-gcc",
        .sysroot = "/opt/sysroots/x64",
        .object_paths = &.{"a.o"},
        .output_path = "app",
    });
    defer {
        for (lin_argv) |a| std.testing.allocator.free(a);
        std.testing.allocator.free(lin_argv);
    }
    try std.testing.expectEqualStrings("--sysroot=/opt/sysroots/x64", lin_argv[1]);

    const win_argv = try buildLinkArgv(std.testing.allocator, .{
        .target = target_mod.Target.x86_64_windows,
        .linker_exe = "lld-link",
        .sysroot = "C:\\WinSDK\\Lib",
        .object_paths = &.{"a.obj"},
        .output_path = "app.exe",
    });
    defer {
        for (win_argv) |a| std.testing.allocator.free(a);
        std.testing.allocator.free(win_argv);
    }
    try std.testing.expectEqualStrings("/LIBPATH:C:\\WinSDK\\Lib", win_argv[1]);
    try std.testing.expectEqualStrings("a.obj", win_argv[2]);
    try std.testing.expectEqualStrings("/OUT:app.exe", win_argv[3]);
    try std.testing.expectEqual(@as(usize, 4), win_argv.len);

    // Missing explicit linker fails with actionable error.
    try std.testing.expectError(
        error.LinkerNotFound,
        linkExecutable(std.testing.allocator, std.testing.io, .{
            .target = target_mod.Target.aarch64_macos,
            .linker_exe = "/nonexistent/hadron_missing_linker_xyz",
            .object_paths = &.{"a.o"},
            .output_path = "app",
        }),
    );
}
