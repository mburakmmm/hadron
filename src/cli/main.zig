const std = @import("std");
const hadron = @import("hadron");

const EXIT_OK: u8 = 0;
const EXIT_CLI_IO: u8 = 1;
const EXIT_INVALID_IR: u8 = 2;
const EXIT_UNSUPPORTED: u8 = 3;
const EXIT_RUNTIME_TRAP: u8 = 4;
const EXIT_RESOURCE_LIMIT: u8 = 5;

const Command = enum {
    help,
    version,
    verify,
    format,
    run,
    build,
    explain,
    schema,
    targets,
    target_info,
    archive,
    link,
};

const EmitKind = enum {
    obj,
    exe,
};

const ParsedArgs = struct {
    cmd: Command,
    json: bool = false,
    file_path: ?[]const u8 = null,
    output_path: ?[]const u8 = null,
    emit_kind: EmitKind = .obj,
    opt_level: u32 = 0,
    opt_explicit: bool = false,
    pic: bool = false,
    unwind_tables: bool = true,
    line_tables: bool = true,
    engine: []const u8 = "interpreter",
    target_triple: ?[]const u8 = null,
    cpu: ?[]const u8 = null,
    features: ?[]const u8 = null,
    linker_exe: ?[]const u8 = null,
    sysroot: ?[]const u8 = null,
    func_name: []const u8 = "main",
    max_steps: ?u64 = null,
    limits: hadron.limits.ResourceLimits = .{},
    op_filter: ?[]const u8 = null,
    raw_args: std.ArrayList([]const u8) = .empty,
    link_inputs: std.ArrayList([]const u8) = .empty,
    /// `archive` and `link`: the files, in order.
    files: std.ArrayList([]const u8) = .empty,
    entry: []const u8 = "_start",
    archive_kind: ?hadron.object.archive.Kind = null,

    fn deinit(self: *ParsedArgs, allocator: std.mem.Allocator) void {
        self.raw_args.deinit(allocator);
        self.link_inputs.deinit(allocator);
        self.files.deinit(allocator);
    }
};

fn writeJsonString(w: *std.Io.Writer, s: []const u8) !void {
    try w.writeByte('"');
    for (s) |c| {
        switch (c) {
            '"' => try w.writeAll("\\\""),
            '\\' => try w.writeAll("\\\\"),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => {
                if (c < 0x20) {
                    try w.print("\\u{x:0>4}", .{c});
                } else {
                    try w.writeByte(c);
                }
            },
        }
    }
    try w.writeByte('"');
}

/// `--max-input-bytes` for `max_input_bytes`, and so on for every limit.
fn limitFlag(limit: hadron.limits.Limit) []const u8 {
    return switch (limit) {
        inline else => |l| comptime blk: {
            var name = ("--" ++ @tagName(l)).*;
            std.mem.replaceScalar(u8, &name, '_', '-');
            const text = name;
            break :blk &text;
        },
    };
}

fn limitOfFlag(flag: []const u8) ?hadron.limits.Limit {
    return for (std.enums.values(hadron.limits.Limit)) |l| {
        if (std.mem.eql(u8, limitFlag(l), flag)) break l;
    } else null;
}

fn parseCliArgs(allocator: std.mem.Allocator, argv: []const []const u8) !ParsedArgs {
    if (argv.len <= 1) return .{ .cmd = .help };

    const cmd_str = argv[1];
    const cmd: Command = if (std.mem.eql(u8, cmd_str, "--help") or std.mem.eql(u8, cmd_str, "-h") or std.mem.eql(u8, cmd_str, "help"))
        .help
    else if (std.mem.eql(u8, cmd_str, "--version") or std.mem.eql(u8, cmd_str, "-V") or std.mem.eql(u8, cmd_str, "version"))
        .version
    else if (std.mem.eql(u8, cmd_str, "verify"))
        .verify
    else if (std.mem.eql(u8, cmd_str, "format"))
        .format
    else if (std.mem.eql(u8, cmd_str, "run"))
        .run
    else if (std.mem.eql(u8, cmd_str, "build"))
        .build
    else if (std.mem.eql(u8, cmd_str, "explain"))
        .explain
    else if (std.mem.eql(u8, cmd_str, "schema"))
        .schema
    else if (std.mem.eql(u8, cmd_str, "targets"))
        .targets
    else if (std.mem.eql(u8, cmd_str, "target-info"))
        .target_info
    else if (std.mem.eql(u8, cmd_str, "archive"))
        .archive
    else if (std.mem.eql(u8, cmd_str, "link"))
        .link
    else
        return error.UnknownCommand;

    var res: ParsedArgs = .{ .cmd = cmd };
    errdefer res.deinit(allocator);

    var i: usize = 2;
    while (i < argv.len) : (i += 1) {
        const a = argv[i];
        if (std.mem.eql(u8, a, "--json")) {
            res.json = true;
        } else if (std.mem.startsWith(u8, a, "--engine=")) {
            res.engine = a["--engine=".len..];
        } else if (std.mem.startsWith(u8, a, "--target=")) {
            res.target_triple = a["--target=".len..];
        } else if (std.mem.startsWith(u8, a, "--cpu=")) {
            res.cpu = a["--cpu=".len..];
        } else if (std.mem.startsWith(u8, a, "--features=")) {
            res.features = a["--features=".len..];
        } else if (std.mem.startsWith(u8, a, "--func=")) {
            res.func_name = a["--func=".len..];
        } else if (std.mem.startsWith(u8, a, "--op=")) {
            res.op_filter = a["--op=".len..];
        } else if (std.mem.startsWith(u8, a, "--emit=")) {
            const val = a["--emit=".len..];
            if (std.mem.eql(u8, val, "obj")) {
                res.emit_kind = .obj;
            } else if (std.mem.eql(u8, val, "exe")) {
                res.emit_kind = .exe;
            } else {
                return error.InvalidFlagValue;
            }
        } else if (std.mem.startsWith(u8, a, "--output=")) {
            res.output_path = a["--output=".len..];
        } else if (std.mem.eql(u8, a, "-o")) {
            if (i + 1 >= argv.len) return error.InvalidFlagValue;
            i += 1;
            res.output_path = argv[i];
        } else if (std.mem.eql(u8, a, "--pic")) {
            res.pic = true;
        } else if (std.mem.eql(u8, a, "--no-unwind-tables")) {
            res.unwind_tables = false;
        } else if (std.mem.eql(u8, a, "--no-line-tables")) {
            res.line_tables = false;
        } else if (std.mem.eql(u8, a, "-O0")) {
            res.opt_level = 0;
            res.opt_explicit = true;
        } else if (std.mem.eql(u8, a, "-O1")) {
            res.opt_level = 1;
            res.opt_explicit = true;
        } else if (std.mem.eql(u8, a, "-O2")) {
            res.opt_level = 2;
            res.opt_explicit = true;
        } else if (std.mem.eql(u8, a, "-O3")) {
            res.opt_level = 3;
            res.opt_explicit = true;
        } else if (std.mem.eql(u8, a, "-Os")) {
            res.opt_level = 4;
            res.opt_explicit = true;
        } else if (std.mem.eql(u8, a, "-Oz")) {
            res.opt_level = 5;
            res.opt_explicit = true;
        } else if (std.mem.startsWith(u8, a, "--opt=")) {
            const ov = a["--opt=".len..];
            res.opt_explicit = true;
            if (std.mem.eql(u8, ov, "O0") or std.mem.eql(u8, ov, "o0")) {
                res.opt_level = 0;
            } else if (std.mem.eql(u8, ov, "O1") or std.mem.eql(u8, ov, "o1")) {
                res.opt_level = 1;
            } else if (std.mem.eql(u8, ov, "O2") or std.mem.eql(u8, ov, "o2")) {
                res.opt_level = 2;
            } else if (std.mem.eql(u8, ov, "O3") or std.mem.eql(u8, ov, "o3")) {
                res.opt_level = 3;
            } else if (std.mem.eql(u8, ov, "Os") or std.mem.eql(u8, ov, "os")) {
                res.opt_level = 4;
            } else if (std.mem.eql(u8, ov, "Oz") or std.mem.eql(u8, ov, "oz")) {
                res.opt_level = 5;
            } else {
                return error.InvalidFlagValue;
            }
        } else if (std.mem.startsWith(u8, a, "--linker=")) {
            res.linker_exe = a["--linker=".len..];
        } else if (std.mem.startsWith(u8, a, "--sysroot=")) {
            res.sysroot = a["--sysroot=".len..];
        } else if (std.mem.startsWith(u8, a, "--link-input=")) {
            try res.link_inputs.append(allocator, a["--link-input=".len..]);
        } else if (cmd == .link and std.mem.startsWith(u8, a, "--entry=")) {
            res.entry = a["--entry=".len..];
        } else if (cmd == .archive and std.mem.startsWith(u8, a, "--format=")) {
            res.archive_kind = std.meta.stringToEnum(hadron.object.archive.Kind, a["--format=".len..]) orelse return error.InvalidFlagValue;
        } else if (std.mem.startsWith(u8, a, "--max-steps=")) {
            res.max_steps = std.fmt.parseInt(u64, a["--max-steps=".len..], 10) catch return error.InvalidFlagValue;
        } else if (std.mem.startsWith(u8, a, "--max-")) {
            const eq = std.mem.indexOfScalar(u8, a, '=') orelse return error.UnknownFlag;
            const limit = limitOfFlag(a[0..eq]) orelse return error.UnknownFlag;
            const value = std.fmt.parseInt(u64, a[eq + 1 ..], 10) catch return error.InvalidFlagValue;
            if (!res.limits.set(limit, value)) return error.InvalidFlagValue;
        } else if (std.mem.startsWith(u8, a, "--arg=")) {
            try res.raw_args.append(allocator, a["--arg=".len..]);
        } else if (std.mem.startsWith(u8, a, "-")) {
            return error.UnknownFlag;
        } else if (cmd == .archive or cmd == .link) {
            try res.files.append(allocator, a);
        } else {
            if (res.file_path != null) return error.UnexpectedArguments;
            res.file_path = a;
        }
    }

    switch (cmd) {
        .help, .version => if (res.file_path != null) return error.UnexpectedArguments,
        .verify, .format, .run, .build, .explain => if (res.file_path == null) return error.MissingInputFile,
        .schema, .targets, .target_info => if (res.file_path != null) return error.UnexpectedArguments,
        .archive, .link => if (res.files.items.len == 0) return error.MissingInputFile,
    }
    return res;
}

fn parseTypedArg(spec: []const u8) !hadron.interp.value.RuntimeValue {
    const colon = std.mem.indexOfScalar(u8, spec, ':') orelse return error.InvalidArgSpec;
    const ty_name = spec[0..colon];
    const val_str = spec[colon + 1 ..];

    if (std.mem.eql(u8, ty_name, "bool")) {
        if (std.mem.eql(u8, val_str, "true")) return .{ .bool_val = true };
        if (std.mem.eql(u8, val_str, "false")) return .{ .bool_val = false };
        return error.InvalidArgSpec;
    }
    if (std.mem.eql(u8, ty_name, "i8")) {
        const v = std.fmt.parseInt(i16, val_str, 0) catch return error.InvalidArgSpec;
        if (v < -128 or v > 255) return error.InvalidArgSpec;
        return .{ .i8_val = @truncate(@as(u16, @bitCast(v))) };
    }
    if (std.mem.eql(u8, ty_name, "i16")) {
        const v = std.fmt.parseInt(i32, val_str, 0) catch return error.InvalidArgSpec;
        if (v < -32768 or v > 65535) return error.InvalidArgSpec;
        return .{ .i16_val = @truncate(@as(u32, @bitCast(v))) };
    }
    if (std.mem.eql(u8, ty_name, "i32")) {
        const v = std.fmt.parseInt(i64, val_str, 0) catch return error.InvalidArgSpec;
        if (v < std.math.minInt(i32) or v > std.math.maxInt(u32)) return error.InvalidArgSpec;
        return .{ .i32_val = @truncate(@as(u64, @bitCast(v))) };
    }
    if (std.mem.eql(u8, ty_name, "i64")) {
        const v = std.fmt.parseInt(i128, val_str, 0) catch return error.InvalidArgSpec;
        if (v < std.math.minInt(i64) or v > std.math.maxInt(u64)) return error.InvalidArgSpec;
        return .{ .i64_val = @truncate(@as(u128, @bitCast(v))) };
    }
    if (std.mem.eql(u8, ty_name, "i128")) {
        const v = std.fmt.parseInt(i128, val_str, 0) catch {
            const u = std.fmt.parseInt(u128, val_str, 0) catch return error.InvalidArgSpec;
            return .{ .i128_val = u };
        };
        return .{ .i128_val = @bitCast(v) };
    }
    if (std.mem.eql(u8, ty_name, "f16")) {
        if (std.mem.startsWith(u8, val_str, "0x")) {
            const bits = std.fmt.parseInt(u16, val_str, 0) catch return error.InvalidArgSpec;
            return .{ .f16_bits = bits };
        }
        const v = std.fmt.parseFloat(f64, val_str) catch return error.InvalidArgSpec;
        return .{ .f16_bits = hadron.target.math_helpers.f64BitsToF16(@bitCast(v)) };
    }
    if (std.mem.eql(u8, ty_name, "bf16")) {
        if (std.mem.startsWith(u8, val_str, "0x")) {
            const bits = std.fmt.parseInt(u16, val_str, 0) catch return error.InvalidArgSpec;
            return .{ .bf16_bits = bits };
        }
        const v = std.fmt.parseFloat(f64, val_str) catch return error.InvalidArgSpec;
        return .{ .bf16_bits = hadron.target.math_helpers.f64BitsToBf16(@bitCast(v)) };
    }
    if (std.mem.eql(u8, ty_name, "isize")) {
        const v = std.fmt.parseInt(i128, val_str, 0) catch return error.InvalidArgSpec;
        if (v < std.math.minInt(i64) or v > std.math.maxInt(u64)) return error.InvalidArgSpec;
        return .{ .isize_val = @truncate(@as(u128, @bitCast(v))) };
    }
    if (std.mem.eql(u8, ty_name, "f32")) {
        const v = std.fmt.parseFloat(f32, val_str) catch return error.InvalidArgSpec;
        return .{ .f32_bits = @bitCast(v) };
    }
    if (std.mem.eql(u8, ty_name, "f64")) {
        const v = std.fmt.parseFloat(f64, val_str) catch return error.InvalidArgSpec;
        return .{ .f64_bits = @bitCast(v) };
    }
    return error.InvalidArgSpec;
}

fn writeHelp(writer: *std.Io.Writer) !void {
    try writer.writeAll(
        \\Usage: hadron <command> [options] [file]
        \\
        \\Implemented M02 commands:
        \\  help, --help, -h                               Show this help message
        \\  version, --version, -V                         Show compiler, HIR, and C ABI versions
        \\  verify [--json] <file.hir>                     Parse and verify an HIR module
        \\  format <file.hir>                              Print canonical HIR text
        \\  run [opts] <file.hir>                          Execute a verified function
        \\      --engine=interpreter                       Execution engine
        \\      --target=<triple>                          Target descriptor override
        \\      --func=<name>                              Entry function name (default: main)
        \\      --arg=<type>:<val>                         Scalar input argument (repeatable)
        \\      --max-steps=<N>                            Step limit override
        \\      --json                                     Structured JSON output
        \\  build [opts] <file.hir>                        Compile AOT Mach-O object or linked executable
        \\      --emit=obj|exe                             Output artifact kind (default: obj)
        \\      -o <path>, --output=<path>                 Output file path
        \\      --target=<triple>                          Target triple (default: native)
        \\      --cpu=<name>                               Target CPU profile (e.g. generic, apple-m4, x86-64-v3, znver4)
        \\      --features=<+f,-f,...>                     Target ISA feature toggles
        \\      -O0, -O1, -O2, -O3, -Os, -Oz               Optimization level (O1 vectorizes loops; O2/O3 loops+SLP; Os/Oz SLP only)
        \\      --pic                                      Code for a shared library (needed on Linux only)
        \\      --no-unwind-tables                         Leave out the tables that debuggers and profilers read callers from
        \\      --no-line-tables                           Leave out the source lines that `loc` in the HIR gives to debuggers
        \\      --linker=<path>                            Explicit platform linker executable
        \\      --sysroot=<path>                           Explicit SDK/sysroot for linking
        \\      --link-input=<path>                        Additional object/archive/C input for link
        \\      --json                                     Structured JSON output
        \\  archive -o <lib.a> [--format=gnu|darwin|coff] [--json] <file>...
        \\                                                 Write a static archive with a symbol index (no external tool)
        \\  link -o <app> [--entry=<symbol>] [--json] <file.o|lib.a>...
        \\                                                 Link a static x86-64 Linux executable without startup code (no external tool)
        \\  explain [--opt=O0|O1|O2|O3|Os|Oz] [--target=...] [--cpu=...] [--features=...] [--json] <file.hir>  Show optimizer metrics and pass remarks
        \\  verify, format, run, build and explain also take the limits on their input, --max-<limit>=<N>:
        \\      input-bytes, nesting-depth, types, symbols, functions, blocks-per-func, insts-per-func, values-per-func,
        \\      vector-lanes, aggregate-fields, diagnostics, interp-steps
        \\  schema [--op=<mnemonic>] [--json]              Inspect enabled HIR opcode schema
        \\  targets [--json]                               List configured targets and AOT support
        \\  target-info [--target=<triple>] [--json]       Inspect target layout and capabilities
        \\
    );
}

fn writeVersion(writer: *std.Io.Writer) !void {
    const abi = hadron.version.packAbiVersion();
    const major: u16 = @truncate(abi >> 16);
    const minor: u16 = @truncate(abi & 0xffff);
    try writer.print(
        "hadron {s} (hir {s}, c-abi {d}.{d}, engines: interpreter, aot-o0/o1/o2/o3/os/oz(aarch64-macos,aarch64-linux,x86_64-linux,x86_64-windows); jit/nfe/gpu: unsupported)\n",
        .{
            hadron.version.compiler_version,
            hadron.version.hir_format_version,
            major,
            minor,
        },
    );
}

fn writeDiagnosticsText(w: *std.Io.Writer, bag: *const hadron.diag.DiagnosticBag) !void {
    for (bag.items.items) |d| {
        if (d.span) |sp| {
            try w.print("{d}:{d}: ", .{ sp.line, sp.col });
        }
        try w.print("{s} [{s}]: {s}\n", .{ d.severity.name(), d.code, d.message });
    }
}

fn writeDiagnosticsJsonArray(w: *std.Io.Writer, bag: *const hadron.diag.DiagnosticBag) !void {
    try w.writeByte('[');
    for (bag.items.items, 0..) |d, i| {
        if (i > 0) try w.writeByte(',');
        try w.writeAll("{\"code\":");
        try writeJsonString(w, d.code);
        try w.writeAll(",\"severity\":");
        try writeJsonString(w, d.severity.name());
        if (d.function) |f| {
            try w.writeAll(",\"function\":");
            try writeJsonString(w, f);
        }
        if (d.block) |b| {
            try w.writeAll(",\"block\":");
            try writeJsonString(w, b);
        }
        if (d.span) |sp| {
            try w.print(",\"span\":{{\"start\":{d},\"end\":{d},\"line\":{d},\"col\":{d}}}", .{ sp.start, sp.end, sp.line, sp.col });
        }
        try w.writeAll(",\"message\":");
        try writeJsonString(w, d.message);
        try w.writeByte('}');
    }
    try w.writeByte(']');
}

fn writeRuntimeValueJson(w: *std.Io.Writer, rv: hadron.interp.value.RuntimeValue) error{WriteFailed}!void {
    switch (rv) {
        .bool_val => |b| try w.print("{{\"type\":\"bool\",\"value\":{}}}", .{b}),
        .i8_val => |v| try w.print("{{\"type\":\"i8\",\"value\":{d}}}", .{v}),
        .i16_val => |v| try w.print("{{\"type\":\"i16\",\"value\":{d}}}", .{v}),
        .i32_val => |v| try w.print("{{\"type\":\"i32\",\"value\":{d}}}", .{v}),
        .i64_val => |v| try w.print("{{\"type\":\"i64\",\"value\":{d}}}", .{v}),
        .i128_val => |v| try w.print("{{\"type\":\"i128\",\"bits\":\"0x{x:0>32}\"}}", .{v}),
        .isize_val => |v| try w.print("{{\"type\":\"isize\",\"value\":{d}}}", .{v}),
        .f16_bits => |b| try w.print("{{\"type\":\"f16\",\"bits\":\"0x{x:0>4}\"}}", .{b}),
        .bf16_bits => |b| try w.print("{{\"type\":\"bf16\",\"bits\":\"0x{x:0>4}\"}}", .{b}),
        .f32_bits => |b| try w.print("{{\"type\":\"f32\",\"bits\":\"0x{x:0>8}\"}}", .{b}),
        .f64_bits => |b| try w.print("{{\"type\":\"f64\",\"bits\":\"0x{x:0>16}\"}}", .{b}),
        .ptr_val => |p| try w.print("{{\"type\":\"ptr\",\"addr\":\"0x{x}\",\"provenance\":{}}}", .{ p.addr, p.has_provenance }),
        .fnptr_val => |fp| try w.print("{{\"type\":\"fnptr\",\"func_idx\":{d}}}", .{fp.func_idx}),
        .vec_val => |vv| {
            try w.writeAll("{\"type\":\"vec\",\"lanes\":[");
            for (vv.lanes, 0..) |lane, i| {
                if (i > 0) try w.writeByte(',');
                try writeRuntimeValueJson(w, lane);
            }
            try w.writeAll("]}");
        },
        .agg_val => |av| {
            try w.writeAll("{\"type\":\"aggregate\",\"fields\":[");
            for (av.fields, 0..) |field, i| {
                if (i > 0) try w.writeByte(',');
                try writeRuntimeValueJson(w, field);
            }
            try w.writeAll("]}");
        },
    }
}

fn writeRuntimeValueText(w: *std.Io.Writer, rv: hadron.interp.value.RuntimeValue) error{WriteFailed}!void {
    switch (rv) {
        .bool_val => |b| try w.print("bool:{}", .{b}),
        .i8_val => |v| try w.print("i8:{d}", .{v}),
        .i16_val => |v| try w.print("i16:{d}", .{v}),
        .i32_val => |v| try w.print("i32:{d}", .{v}),
        .i64_val => |v| try w.print("i64:{d}", .{v}),
        .i128_val => |v| try w.print("i128:0x{x:0>32}", .{v}),
        .isize_val => |v| try w.print("isize:{d}", .{v}),
        .f16_bits => |b| try w.print("f16:0x{x:0>4}", .{b}),
        .bf16_bits => |b| try w.print("bf16:0x{x:0>4}", .{b}),
        .f32_bits => |b| try w.print("f32:0x{x:0>8}", .{b}),
        .f64_bits => |b| try w.print("f64:0x{x:0>16}", .{b}),
        .ptr_val => |p| try w.print("ptr:0x{x}", .{p.addr}),
        .fnptr_val => |fp| try w.print("fnptr:{d}", .{fp.func_idx}),
        .vec_val => |vv| {
            try w.writeAll("vec:[");
            for (vv.lanes, 0..) |lane, i| {
                if (i > 0) try w.writeAll(", ");
                try writeRuntimeValueText(w, lane);
            }
            try w.writeByte(']');
        },
        .agg_val => |av| {
            try w.writeAll("{");
            for (av.fields, 0..) |field, i| {
                if (i > 0) try w.writeAll(", ");
                try writeRuntimeValueText(w, field);
            }
            try w.writeByte('}');
        },
    }
}

fn readInputFileBounded(allocator: std.mem.Allocator, io: std.Io, path: []const u8, max_bytes: u64) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(@intCast(max_bytes)));
}

fn refuseInput(stdout: *std.Io.Writer, stderr: *std.Io.Writer, json: bool, path: []const u8, limits: hadron.limits.ResourceLimits, err: anyerror) !u8 {
    const too_long = err == error.StreamTooLong;
    if (json) {
        try stdout.writeAll("{\"ok\":false,\"stage\":\"io\",\"error\":");
        try writeJsonString(stdout, if (too_long) "ResourceLimitExceeded" else @errorName(err));
        if (too_long) try stdout.print(",\"limit\":\"max_input_bytes\",\"value\":{d}", .{limits.max_input_bytes});
        try stdout.writeAll("}\n");
        try stdout.flush();
    } else {
        if (too_long)
            try stderr.print("hadron: '{s}': resource limit max_input_bytes ({d}) exceeded (raise it with --max-input-bytes=<N>)\n", .{ path, limits.max_input_bytes })
        else
            try stderr.print("hadron: failed to read '{s}': {s}\n", .{ path, @errorName(err) });
        try stderr.flush();
    }
    return if (too_long) EXIT_RESOURCE_LIMIT else EXIT_CLI_IO;
}

fn parseExitCode(err: anyerror) u8 {
    return switch (err) {
        error.UnsupportedCapability, error.UnsupportedVersion => EXIT_UNSUPPORTED,
        error.ResourceLimitExceeded, error.IdOverflow => EXIT_RESOURCE_LIMIT,
        else => EXIT_INVALID_IR,
    };
}

/// A pass needed more of something than the limits allow. Null: it failed for another reason.
fn refuseGrowth(stdout: *std.Io.Writer, stderr: *std.Io.Writer, json: bool, mod: *const hadron.hir.module.Module, err: anyerror) !?u8 {
    if (err != error.ResourceLimitExceeded) return null;
    const limit = mod.limitHit() orelse return null;
    const value = mod.ctx.limits.get(limit);
    if (json) {
        try stdout.print("{{\"ok\":false,\"stage\":\"optimize\",\"error\":\"ResourceLimitExceeded\",\"limit\":\"{s}\",\"value\":{d}}}\n", .{ @tagName(limit), value });
        try stdout.flush();
    } else {
        try stderr.print("hadron: resource limit {s} ({d}) exceeded while optimizing (raise it with {s}=<N>)\n", .{ @tagName(limit), value, limitFlag(limit) });
        try stderr.flush();
    }
    return EXIT_RESOURCE_LIMIT;
}

fn handleVerifyOrRun(
    allocator: std.mem.Allocator,
    io: std.Io,
    parsed: *const ParsedArgs,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) !u8 {
    const limits = parsed.limits;
    const path = parsed.file_path.?;

    const source = readInputFileBounded(allocator, io, path, limits.max_input_bytes) catch |err| return refuseInput(stdout, stderr, parsed.json, path, limits, err);
    defer allocator.free(source);

    var ctx = hadron.context.Context.init(allocator, limits);
    defer ctx.deinit() catch {};

    var diags = hadron.diag.DiagnosticBag.init(allocator, limits.max_diagnostics);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, source, &diags) catch |err| {
        const code = parseExitCode(err);
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"parse\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return code;
    };
    defer mod.deinit();

    if (parsed.cmd == .format) {
        try hadron.hir.printer.printModule(&mod, stdout);
        try stdout.flush();
        return EXIT_OK;
    }

    hadron.hir.verifier.verify(&mod, &diags, .{}) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"verify\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return EXIT_INVALID_IR;
    };

    if (parsed.cmd == .verify) {
        if (parsed.json) {
            try stdout.print("{{\"ok\":true,\"functions\":{d},\"globals\":{d},\"diagnostics\":[]}}\n", .{
                mod.functions.items.len,
                mod.globals.items.len,
            });
        } else {
            try stdout.print("verified {s} ({d} functions, {d} globals)\n", .{
                path,
                mod.functions.items.len,
                mod.globals.items.len,
            });
        }
        try stdout.flush();
        return EXIT_OK;
    }

    // `run` command
    if (!std.mem.eql(u8, parsed.engine, "interpreter")) {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":");
            try writeJsonString(stdout, "only --engine=interpreter is supported in M01");
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: engine '{s}' is unsupported in M01 (use --engine=interpreter)\n", .{parsed.engine});
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    }

    var target_opt: ?hadron.target.descriptor.Target = null;
    if (parsed.target_triple) |triple| {
        target_opt = hadron.target.descriptor.Target.fromTriple(triple) catch {
            if (parsed.json) {
                try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"unsupported target triple\"}\n");
                try stdout.flush();
            } else {
                try stderr.print("hadron: unsupported target '{s}'\n", .{triple});
                try stderr.flush();
            }
            return EXIT_UNSUPPORTED;
        };
    }

    var rt_args: std.ArrayList(hadron.interp.value.RuntimeValue) = .empty;
    defer rt_args.deinit(allocator);
    for (parsed.raw_args.items) |spec| {
        const rv = parseTypedArg(spec) catch {
            try stderr.print("hadron: invalid --arg specification '{s}' (expected <type>:<value>)\n", .{spec});
            try stderr.flush();
            return EXIT_CLI_IO;
        };
        try rt_args.append(allocator, rv);
    }

    var outcome = hadron.interp.engine.runFunction(allocator, &mod, parsed.func_name, rt_args.items, .{
        .target = target_opt,
        .max_steps = parsed.max_steps,
    }) catch |err| {
        const code: u8 = if (err == error.UnsupportedTarget) EXIT_UNSUPPORTED else EXIT_CLI_IO;
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"error\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: run error: {s}\n", .{@errorName(err)});
            try stderr.flush();
        }
        return code;
    };
    defer outcome.deinit();

    switch (outcome.status) {
        .returned => |vals| {
            if (parsed.json) {
                try stdout.print("{{\"ok\":true,\"status\":\"returned\",\"steps\":{d},\"results\":[", .{outcome.steps_executed});
                for (vals, 0..) |rv, idx| {
                    if (idx > 0) try stdout.writeByte(',');
                    try writeRuntimeValueJson(stdout, rv);
                }
                try stdout.writeAll("]}\n");
            } else {
                try stdout.print("returned ({d} steps):", .{outcome.steps_executed});
                if (vals.len == 0) {
                    try stdout.writeAll(" void");
                } else {
                    for (vals) |rv| {
                        try stdout.writeByte(' ');
                        try writeRuntimeValueText(stdout, rv);
                    }
                }
                try stdout.writeByte('\n');
            }
            try stdout.flush();
            return EXIT_OK;
        },
        .trapped => |msg| {
            if (parsed.json) {
                try stdout.print("{{\"ok\":false,\"status\":\"trapped\",\"steps\":{d},\"trap\":", .{outcome.steps_executed});
                try writeJsonString(stdout, msg);
                try stdout.writeAll("}\n");
            } else {
                try stdout.print("trapped: {s} ({d} steps)\n", .{ msg, outcome.steps_executed });
            }
            try stdout.flush();
            return EXIT_RUNTIME_TRAP;
        },
        .memory_violation => |mv| {
            if (parsed.json) {
                try stdout.print("{{\"ok\":false,\"status\":\"memory_violation\",\"steps\":{d},\"violation\":", .{outcome.steps_executed});
                try writeJsonString(stdout, @tagName(mv));
                try stdout.writeAll("}\n");
            } else {
                try stdout.print("memory_violation: {s} ({d} steps)\n", .{ @tagName(mv), outcome.steps_executed });
            }
            try stdout.flush();
            return EXIT_RUNTIME_TRAP;
        },
        .resource_limit => |rl| {
            if (parsed.json) {
                try stdout.print("{{\"ok\":false,\"status\":\"resource_limit\",\"steps\":{d},\"limit\":", .{outcome.steps_executed});
                try writeJsonString(stdout, @tagName(rl));
                try stdout.writeAll("}\n");
            } else {
                try stdout.print("resource_limit: {s} ({d} steps){s}\n", .{ @tagName(rl), outcome.steps_executed, if (rl == .steps_exceeded) "; raise the limit with --max-steps=<N>" else "" });
            }
            try stdout.flush();
            return EXIT_RESOURCE_LIMIT;
        },
        .unsupported => |msg| {
            if (parsed.json) {
                try stdout.print("{{\"ok\":false,\"status\":\"unsupported\",\"steps\":{d},\"message\":", .{outcome.steps_executed});
                try writeJsonString(stdout, msg);
                try stdout.writeAll("}\n");
            } else {
                try stdout.print("unsupported: {s}\n", .{msg});
            }
            try stdout.flush();
            return EXIT_UNSUPPORTED;
        },
    }
}

fn handleSchema(parsed: *const ParsedArgs, stdout: *std.Io.Writer, stderr: *std.Io.Writer) !u8 {
    if (parsed.op_filter) |filter| {
        const op = hadron.hir.opcodes.lookup(filter) orelse {
            if (parsed.json) {
                try stdout.writeAll("{\"ok\":false,\"error\":\"unknown opcode\"}\n");
                try stdout.flush();
            } else {
                try stderr.print("hadron: unknown opcode '{s}'\n", .{filter});
                try stderr.flush();
            }
            return EXIT_CLI_IO;
        };
        const info = hadron.hir.opcodes.info(op);
        if (parsed.json) {
            try stdout.print(
                "{{\"schema_version\":\"{s}\",\"hir_version\":\"{s}\",\"opcodes\":[{{\"id\":{d},\"mnemonic\":\"{s}\",\"family\":\"{s}\",\"syntax\":\"{s}\",\"has_type_param\":{},\"result_count\":\"{s}\",\"is_terminator\":{},\"may_trap\":{},\"has_side_effects\":{},\"capability\":\"{s}\"}}]}}\n",
                .{
                    hadron.hir.opcodes.schema_version,
                    hadron.hir.opcodes.hir_version,
                    info.id,
                    info.mnemonic,
                    @tagName(info.family),
                    @tagName(info.syntax),
                    info.has_type_param,
                    @tagName(info.result_count),
                    info.is_terminator,
                    info.may_trap,
                    info.has_side_effects,
                    @tagName(info.capability),
                },
            );
        } else {
            try stdout.print("{s} (id={d}, family={s}, syntax={s}, type_param={}, results={s}, term={}, trap={}, effects={})\n", .{
                info.mnemonic,
                info.id,
                @tagName(info.family),
                @tagName(info.syntax),
                info.has_type_param,
                @tagName(info.result_count),
                info.is_terminator,
                info.may_trap,
                info.has_side_effects,
            });
        }
        try stdout.flush();
        return EXIT_OK;
    }

    if (parsed.json) {
        try stdout.print("{{\"schema_version\":\"{s}\",\"hir_version\":\"{s}\",\"opcodes\":[", .{
            hadron.hir.opcodes.schema_version,
            hadron.hir.opcodes.hir_version,
        });
        for (hadron.hir.opcodes.table, 0..) |info, i| {
            if (i > 0) try stdout.writeByte(',');
            try stdout.print(
                "{{\"id\":{d},\"mnemonic\":\"{s}\",\"family\":\"{s}\",\"syntax\":\"{s}\",\"has_type_param\":{},\"result_count\":\"{s}\",\"is_terminator\":{},\"may_trap\":{},\"has_side_effects\":{},\"capability\":\"{s}\"}}",
                .{
                    info.id,
                    info.mnemonic,
                    @tagName(info.family),
                    @tagName(info.syntax),
                    info.has_type_param,
                    @tagName(info.result_count),
                    info.is_terminator,
                    info.may_trap,
                    info.has_side_effects,
                    @tagName(info.capability),
                },
            );
        }
        try stdout.writeAll("]}\n");
    } else {
        try stdout.print("Hadron HIR schema {s} ({d} enabled opcodes):\n", .{
            hadron.hir.opcodes.schema_version,
            hadron.hir.opcodes.table.len,
        });
        for (hadron.hir.opcodes.table) |info| {
            try stdout.print("  {d: >3}  {s: <22}  {s: <10}  {s}\n", .{
                info.id,
                info.mnemonic,
                @tagName(info.family),
                @tagName(info.syntax),
            });
        }
    }
    try stdout.flush();
    return EXIT_OK;
}

/// A `tailcall` that the target cannot carry out in the frame of the function called `name`.
fn refuseTail(stdout: *std.Io.Writer, stderr: *std.Io.Writer, json: bool, tgt: hadron.target.descriptor.Target, mod: *const hadron.hir.module.Module, name: hadron.ids.SymbolId) !u8 {
    const text = mod.symbols.resolve(name) orelse "?";
    if (json) {
        try stdout.writeAll("{\"ok\":false,\"stage\":\"abi\",\"error\":\"UnsupportedTailCall\",\"function\":");
        try writeJsonString(stdout, text);
        try stdout.writeAll("}\n");
        try stdout.flush();
    } else {
        try stderr.print("hadron: a tailcall in '{s}' is not possible for {s}: its arguments need more stack than the function received itself, or a copy in the frame that ends\n", .{ text, tgt.canonical_triple });
        try stderr.flush();
    }
    return EXIT_UNSUPPORTED;
}

fn handleBuild(
    gpa: std.mem.Allocator,
    io: std.Io,
    parsed: *const ParsedArgs,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) !u8 {
    const level = hadron.opt.pipeline.OptLevel.fromU32(parsed.opt_level) orelse {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"unknown optimization level (supported: O0, O1, O2, O3, Os, Oz)\"}\n");
            try stdout.flush();
        } else {
            try stderr.writeAll("hadron: unknown optimization level (supported: -O0, -O1, -O2, -O3, -Os, -Oz)\n");
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    const triple = parsed.target_triple orelse "native";
    const tgt = hadron.target.descriptor.Target.fromTriple(triple) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"unsupported target triple\"}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: unsupported target '{s}'\n", .{triple});
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    const tgt_feats = hadron.target.features.parseCpuAndFeatures(tgt, parsed.cpu, parsed.features) catch |err| {
        const msg = switch (err) {
            error.InvalidCpu => "invalid CPU profile for target",
            error.InvalidFeature => "invalid or malformed target ISA feature flag",
            error.UnsupportedFeature => "unsupported target ISA feature for O0 baseline",
        };
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll(",\"message\":");
            try writeJsonString(stdout, msg);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: {s} ({s})\n", .{ msg, @errorName(err) });
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    var pool = hadron.pool.Pool.init(gpa);
    defer pool.deinit();
    const allocator = pool.allocator();

    const limits = parsed.limits;
    const in_path = parsed.file_path.?;
    var source = readInputFileBounded(allocator, io, in_path, limits.max_input_bytes) catch |err| return refuseInput(stdout, stderr, parsed.json, in_path, limits, err);
    defer allocator.free(source);

    var ctx = hadron.context.Context.init(allocator, limits);
    defer ctx.deinit() catch {};

    var diags = hadron.diag.DiagnosticBag.init(allocator, limits.max_diagnostics);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, source, &diags) catch |err| {
        const code = parseExitCode(err);
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"parse\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return code;
    };
    defer mod.deinit();

    hadron.hir.verifier.verify(&mod, &diags, .{}) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"verify\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return EXIT_INVALID_IR;
    };
    // The module holds copies of all names; the text is as large as a tenth of the peak.
    allocator.free(source);
    source = &.{};

    {
        _ = hadron.opt.pipeline.runWithFeatures(allocator, &mod, tgt, tgt_feats, level, null) catch |err| {
            if (err == error.UnsupportedAbiSignature) {
                const name = hadron.opt.aggregates.unsupported(allocator, &mod, tgt, tgt_feats) orelse "a function pointer";
                if (parsed.json) {
                    try stdout.writeAll("{\"ok\":false,\"stage\":\"abi\",\"error\":\"UnsupportedAbiSignature\",\"function\":");
                    try writeJsonString(stdout, name);
                    try stdout.writeAll("}\n");
                    try stdout.flush();
                } else {
                    try stderr.print("hadron: the C signature of '{s}' has a by-value type without a mapping for {s} ({s})\n", .{ name, tgt.canonical_triple, hadron.opt.aggregates.limits_text });
                    try stderr.flush();
                }
                return EXIT_UNSUPPORTED;
            }
            if (err == error.UnsupportedTailCall) return refuseTail(stdout, stderr, parsed.json, tgt, &mod, mod.refused_tail);
            if (try refuseGrowth(stdout, stderr, parsed.json, &mod, err)) |code| return code;
            if (parsed.json) {
                try stdout.writeAll("{\"ok\":false,\"stage\":\"optimize\",\"error\":\"OptFailed\"}\n");
                try stdout.flush();
            } else {
                try stderr.writeAll("hadron: optimization pipeline failed\n");
                try stderr.flush();
            }
            return EXIT_INVALID_IR;
        };
    }

    const obj_bytes = hadron.codegen.aot.compileModuleToObjectWithOptions(
        allocator,
        tgt,
        tgt_feats,
        &mod,
        .{ .opt_level = @backingInt(level), .pic = parsed.pic, .unwind_tables = parsed.unwind_tables, .line_tables = parsed.line_tables },
    ) catch |err| {
        if (err == error.UnsupportedTailCall) return refuseTail(stdout, stderr, parsed.json, tgt, &mod, hadron.codegen.aot.refusedTailCall(allocator, tgt, tgt_feats, &mod));
        const exit_code: u8 = switch (err) {
            error.UnsupportedTarget, error.UnsupportedInstruction, error.UnsupportedAbiSignature, error.UnsupportedTlsAlignment => EXIT_UNSUPPORTED,
            error.LayoutOverflow, error.FrameOverflow, error.AddendOutOfRange, error.RelocationOverflow, error.OffsetOverflow, error.IdOverflow => EXIT_RESOURCE_LIMIT,
            else => EXIT_CLI_IO,
        };
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"codegen\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: codegen failed ({s})\n", .{@errorName(err)});
            try stderr.flush();
        }
        return exit_code;
    };
    defer allocator.free(obj_bytes);

    const out_path = parsed.output_path orelse switch (parsed.emit_kind) {
        .obj => "out.o",
        .exe => "a.out",
    };

    if (parsed.emit_kind == .obj) {
        // Object-only mode MUST NOT invoke any external assembler or linker.
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = out_path, .data = obj_bytes }) catch |err| {
            if (parsed.json) {
                try stdout.writeAll("{\"ok\":false,\"stage\":\"write_obj\",\"error\":");
                try writeJsonString(stdout, @errorName(err));
                try stdout.writeAll("}\n");
                try stdout.flush();
            } else {
                try stderr.print("hadron: failed to write '{s}': {s}\n", .{ out_path, @errorName(err) });
                try stderr.flush();
            }
            return EXIT_CLI_IO;
        };

        if (parsed.json) {
            try stdout.writeAll("{\"ok\":true,\"emit\":\"obj\",\"target\":");
            try writeJsonString(stdout, tgt.canonical_triple);
            try stdout.writeAll(",\"output\":");
            try writeJsonString(stdout, out_path);
            try stdout.print(",\"bytes\":{d},\"invoked_external_tools\":[]}}\n", .{obj_bytes.len});
        } else {
            try stdout.print("emitted object {s} ({d} bytes, target={s})\n", .{
                out_path,
                obj_bytes.len,
                tgt.canonical_triple,
            });
        }
        try stdout.flush();
        return EXIT_OK;
    }

    // --emit=exe: write temporary object file and invoke explicit platform link adapter.
    const tmp_obj_path = try std.fmt.allocPrint(allocator, "{s}.hadron.tmp.o", .{out_path});
    defer allocator.free(tmp_obj_path);
    std.Io.Dir.cwd().writeFile(io, .{ .sub_path = tmp_obj_path, .data = obj_bytes }) catch |err| {
        try stderr.print("hadron: failed to write intermediate object '{s}': {s}\n", .{ tmp_obj_path, @errorName(err) });
        try stderr.flush();
        return EXIT_CLI_IO;
    };
    defer std.Io.Dir.cwd().deleteFile(io, tmp_obj_path) catch {};

    var obj_inputs: std.ArrayList([]const u8) = .empty;
    defer obj_inputs.deinit(allocator);
    try obj_inputs.append(allocator, tmp_obj_path);
    try obj_inputs.appendSlice(allocator, parsed.link_inputs.items);

    var link_out = hadron.link.platform.linkExecutable(allocator, io, .{
        .target = tgt,
        .linker_exe = parsed.linker_exe,
        .sysroot = parsed.sysroot,
        .output_path = out_path,
        .object_paths = obj_inputs.items,
    }) catch |err| {
        const code: u8 = if (err == error.UnsupportedCrossLink) EXIT_UNSUPPORTED else EXIT_CLI_IO;
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"link\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: link failed ({s})\n", .{@errorName(err)});
            try stderr.flush();
        }
        return code;
    };
    defer link_out.deinit();

    if (!link_out.ok) {
        if (parsed.json) {
            try stdout.print("{{\"ok\":false,\"stage\":\"link\",\"exit_code\":{d},\"stderr\":", .{link_out.exit_code});
            try writeJsonString(stdout, link_out.stderr);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: linker exited with code {d}:\n{s}\n", .{ link_out.exit_code, link_out.stderr });
            try stderr.flush();
        }
        return EXIT_CLI_IO;
    }

    if (parsed.json) {
        try stdout.writeAll("{\"ok\":true,\"emit\":\"exe\",\"target\":");
        try writeJsonString(stdout, tgt.canonical_triple);
        try stdout.writeAll(",\"output\":");
        try writeJsonString(stdout, out_path);
        try stdout.writeAll(",\"link_argv\":[");
        for (link_out.argv, 0..) |a, idx| {
            if (idx > 0) try stdout.writeByte(',');
            try writeJsonString(stdout, a);
        }
        try stdout.writeAll("]}\n");
    } else {
        try stdout.print("linked executable {s} (target={s})\n", .{ out_path, tgt.canonical_triple });
    }
    try stdout.flush();
    return EXIT_OK;
}

/// `archive` and `link`: reads the files and writes the output; neither starts another program.
fn handleArchiveOrLink(gpa: std.mem.Allocator, io: std.Io, parsed: *const ParsedArgs, stdout: *std.Io.Writer, stderr: *std.Io.Writer) !u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const fail = struct {
        fn f(p: *const ParsedArgs, out: *std.Io.Writer, err: *std.Io.Writer, name: []const u8, message: []const u8) !void {
            if (p.json) {
                try out.writeAll("{\"ok\":false,\"error\":");
                try writeJsonString(out, name);
                try out.writeAll(",\"message\":");
                try writeJsonString(out, message);
                try out.writeAll("}\n");
                try out.flush();
            } else {
                try err.print("hadron: {s}\n", .{message});
                try err.flush();
            }
        }
    }.f;
    const files = parsed.files.items;
    const contents = try arena.alloc([]const u8, files.len);
    for (files, contents) |path, *c| c.* = readInputFileBounded(arena, io, path, 1 << 30) catch |e| {
        try fail(parsed, stdout, stderr, @errorName(e), try std.fmt.allocPrint(arena, "cannot read '{s}': {s}", .{ path, @errorName(e) }));
        return EXIT_CLI_IO;
    };
    const out_path = parsed.output_path orelse if (parsed.cmd == .link) "a.out" else "out.a";
    const bytes = if (parsed.cmd == .link) linked: {
        const inputs = try arena.alloc(hadron.link.elf_static.Input, files.len);
        for (inputs, files, contents) |*in, path, c| in.* = .{ .name = path, .bytes = c };
        var diag: hadron.link.elf_static.Diagnostic = .{};
        break :linked hadron.link.elf_static.link(arena, inputs, .{ .entry = parsed.entry }, &diag) catch |e| {
            try fail(parsed, stdout, stderr, @errorName(e), if (diag.len > 0) diag.text() else @errorName(e));
            return switch (e) {
                error.Unsupported => EXIT_UNSUPPORTED,
                error.TooLarge, error.RelocationOverflow => EXIT_RESOURCE_LIMIT,
                else => EXIT_CLI_IO,
            };
        };
    } else archived: {
        const members = try arena.alloc(hadron.object.archive.Member, files.len);
        for (members, files, contents) |*m, path, c| m.* = .{ .name = std.fs.path.basename(path), .data = c };
        // The form follows the first object unless it is given.
        const first = contents[0];
        const kind = parsed.archive_kind orelse if (std.mem.startsWith(u8, first, "\xcf\xfa\xed\xfe"))
            hadron.object.archive.Kind.darwin
        else if (std.mem.startsWith(u8, first, "\x64\x86") or std.mem.startsWith(u8, first, "\x64\xaa"))
            hadron.object.archive.Kind.coff
        else
            hadron.object.archive.Kind.gnu;
        break :archived hadron.object.archive.write(arena, kind, members) catch |e| {
            try fail(parsed, stdout, stderr, @errorName(e), try std.fmt.allocPrint(arena, "cannot write the archive: {s}", .{@errorName(e)}));
            return if (e == error.TooLarge) EXIT_RESOURCE_LIMIT else EXIT_CLI_IO;
        };
    };
    std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = out_path,
        .data = bytes,
        .flags = .{ .permissions = if (parsed.cmd == .link) .executable_file else .default_file },
    }) catch |e| {
        try fail(parsed, stdout, stderr, @errorName(e), try std.fmt.allocPrint(arena, "cannot write '{s}': {s}", .{ out_path, @errorName(e) }));
        return EXIT_CLI_IO;
    };
    if (parsed.json) {
        try stdout.writeAll("{\"ok\":true,\"output\":");
        try writeJsonString(stdout, out_path);
        try stdout.print(",\"bytes\":{d},\"invoked_external_tools\":[]}}\n", .{bytes.len});
    } else try stdout.print("{s} {s} ({d} bytes)\n", .{ if (parsed.cmd == .link) "linked" else "archived", out_path, bytes.len });
    try stdout.flush();
    return EXIT_OK;
}

fn handleExplain(
    allocator: std.mem.Allocator,
    io: std.Io,
    parsed: *const ParsedArgs,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) !u8 {
    const raw_opt: u32 = if (parsed.opt_explicit) parsed.opt_level else 2;
    const level = hadron.opt.pipeline.OptLevel.fromU32(raw_opt) orelse {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"unknown optimization level (supported: O0, O1, O2, O3, Os, Oz)\"}\n");
            try stdout.flush();
        } else {
            try stderr.writeAll("hadron: unknown optimization level (supported: O0, O1, O2, O3, Os, Oz)\n");
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    const triple = parsed.target_triple orelse "native";
    const tgt = hadron.target.descriptor.Target.fromTriple(triple) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"unsupported target triple\"}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: unsupported target '{s}'\n", .{triple});
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    const limits = parsed.limits;
    const in_path = parsed.file_path.?;
    const source = readInputFileBounded(allocator, io, in_path, limits.max_input_bytes) catch |err| return refuseInput(stdout, stderr, parsed.json, in_path, limits, err);
    defer allocator.free(source);

    var ctx = hadron.context.Context.init(allocator, limits);
    defer ctx.deinit() catch {};
    var diags = hadron.diag.DiagnosticBag.init(allocator, limits.max_diagnostics);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, source, &diags) catch |err| {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"parse\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return parseExitCode(err);
    };
    defer mod.deinit();

    hadron.hir.verifier.verify(&mod, &diags, .{}) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"verify\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return EXIT_INVALID_IR;
    };

    const ex_feats = hadron.target.features.parseCpuAndFeatures(tgt, parsed.cpu, parsed.features) catch |err| {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: invalid or unsupported --cpu/--features for target ({s})\n", .{@errorName(err)});
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    var rl = hadron.opt.budget.RemarkLog.init(allocator, 128);
    defer rl.deinit();

    const metrics = hadron.opt.pipeline.runWithFeatures(allocator, &mod, tgt, ex_feats, level, &rl) catch |err| {
        if (try refuseGrowth(stdout, stderr, parsed.json, &mod, err)) |code| return code;
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"optimize\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: explain optimization failed ({s})\n", .{@errorName(err)});
            try stderr.flush();
        }
        return EXIT_INVALID_IR;
    };

    if (parsed.json) {
        try stdout.print(
            "{{\"ok\":true,\"target\":\"{s}\",\"opt_level\":\"{s}\",\"metrics\":{{\"rounds\":{d},\"changed\":{},\"budget_exhausted\":{},\"rewrites\":{d},\"egraph_applied\":{d},\"loops_vectorized\":{d},\"slp_groups\":{d},\"remarks_applied\":{d},\"remarks_missed\":{d},\"dropped_remarks\":{d}}},\"remarks\":[",
            .{
                tgt.canonical_triple,
                metrics.opt_level.label(),
                metrics.rounds_executed,
                metrics.any_changed,
                metrics.budget_exhausted,
                metrics.total_rewrites,
                metrics.egraph_applied,
                metrics.loops_vectorized,
                metrics.slp_groups,
                metrics.remarks_applied,
                metrics.remarks_missed,
                rl.dropped,
            },
        );
        for (rl.items.items, 0..) |r, idx| {
            if (idx > 0) try stdout.writeByte(',');
            try stdout.writeAll("{\"pass\":");
            try writeJsonString(stdout, r.pass_id);
            try stdout.print(",\"func\":{d},\"kind\":", .{r.func.raw()});
            try writeJsonString(stdout, @tagName(r.kind));
            try stdout.writeAll(",\"reason\":");
            try writeJsonString(stdout, r.reason);
            try stdout.writeByte('}');
        }
        try stdout.writeAll("]}\n");
    } else {
        try stdout.print("explain target={s} opt={s} rounds={d} rewrites={d} egraph={d} loops_vectorized={d} slp_groups={d} applied={d} missed={d}\n", .{
            tgt.canonical_triple,
            metrics.opt_level.label(),
            metrics.rounds_executed,
            metrics.total_rewrites,
            metrics.egraph_applied,
            metrics.loops_vectorized,
            metrics.slp_groups,
            metrics.remarks_applied,
            metrics.remarks_missed,
        });
        for (rl.items.items) |r| {
            try stdout.print("  [{s}] func={d} ({s}): {s}\n", .{ r.pass_id, r.func.raw(), @tagName(r.kind), r.reason });
        }
    }
    try stdout.flush();
    return EXIT_OK;
}

fn handleTargets(parsed: *const ParsedArgs, stdout: *std.Io.Writer) !u8 {
    const list = [_]hadron.target.descriptor.Target{
        hadron.target.descriptor.Target.aarch64_macos,
        hadron.target.descriptor.Target.aarch64_linux,
        hadron.target.descriptor.Target.x86_64_linux,
        hadron.target.descriptor.Target.x86_64_windows,
    };
    if (parsed.json) {
        try stdout.writeAll("{\"ok\":true,\"targets\":[");
        for (list, 0..) |t, idx| {
            if (idx > 0) try stdout.writeByte(',');
            try stdout.print(
                "{{\"triple\":\"{s}\",\"arch\":\"{s}\",\"os\":\"{s}\",\"abi\":\"{s}\",\"object_format\":\"{s}\",\"aot_object\":\"o0,o1,o2,o3,os,oz\",\"interpreter\":\"verified\"}}",
                .{ t.canonical_triple, @tagName(t.arch), @tagName(t.os), @tagName(t.abi), @tagName(t.object_format) },
            );
        }
        try stdout.writeAll("]}\n");
    } else {
        for (list) |t| {
            try stdout.print("{s}\t({s}/{s}/{s}/{s})\taot=o0,o1,o2,o3,os,oz\tinterp=verified\n", .{
                t.canonical_triple,
                @tagName(t.arch),
                @tagName(t.os),
                @tagName(t.abi),
                @tagName(t.object_format),
            });
        }
    }
    try stdout.flush();
    return EXIT_OK;
}

fn handleTargetInfo(parsed: *const ParsedArgs, stdout: *std.Io.Writer, stderr: *std.Io.Writer) !u8 {
    const triple = parsed.target_triple orelse "native";
    const tgt = hadron.target.descriptor.Target.fromTriple(triple) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"unsupported target triple\"}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: unsupported target '{s}'\n", .{triple});
            try stderr.flush();
        }
        return EXIT_UNSUPPORTED;
    };

    const aot_cap = if ((tgt.arch == .aarch64 and (tgt.object_format == .macho or tgt.object_format == .elf)) or
        (tgt.arch == .x86_64 and ((tgt.abi == .sysv and tgt.object_format == .elf) or (tgt.abi == .win64 and tgt.object_format == .coff)))) "o0,o1,o2,o3,os,oz" else "unsupported";

    if (parsed.json) {
        try stdout.print(
            "{{\"ok\":true,\"triple\":\"{s}\",\"arch\":\"{s}\",\"os\":\"{s}\",\"abi\":\"{s}\",\"object_format\":\"{s}\",\"endian\":\"{s}\",\"pointer_bits\":{d},\"pointer_align\":{d},\"engines\":{{\"interpreter\":\"verified\",\"aot_object\":\"{s}\",\"jit\":\"unsupported\",\"nfe\":\"unsupported\",\"gpu\":\"unsupported\"}}}}\n",
            .{
                tgt.canonical_triple,
                @tagName(tgt.arch),
                @tagName(tgt.os),
                @tagName(tgt.abi),
                @tagName(tgt.object_format),
                @tagName(tgt.endian),
                tgt.pointer_bits,
                tgt.pointer_align,
                aot_cap,
            },
        );
    } else {
        try stdout.print(
            "target: {s} (arch={s}, os={s}, abi={s}, object={s}, endian={s}, ptr={d}-bit align {d})\nengines: interpreter=verified, aot_object={s}, jit=unsupported, nfe=unsupported, gpu=unsupported\n",
            .{
                tgt.canonical_triple,
                @tagName(tgt.arch),
                @tagName(tgt.os),
                @tagName(tgt.abi),
                @tagName(tgt.object_format),
                @tagName(tgt.endian),
                tgt.pointer_bits,
                tgt.pointer_align,
                aot_cap,
            },
        );
    }
    try stdout.flush();
    return EXIT_OK;
}

pub fn main(init: std.process.Init) !u8 {
    const gpa = init.gpa;
    const arena_alloc = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena_alloc);
    const io = init.io;

    var stdout_buf: [4096]u8 = undefined;
    var stdout_file_writer: std.Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const stdout_writer = &stdout_file_writer.interface;

    var stderr_buf: [1024]u8 = undefined;
    var stderr_file_writer: std.Io.File.Writer = .init(.stderr(), io, &stderr_buf);
    const stderr_writer = &stderr_file_writer.interface;

    var parsed = parseCliArgs(gpa, args) catch |err| {
        const bad_arg = if (args.len > 1) args[1] else "";
        switch (err) {
            error.UnknownCommand => try stderr_writer.print("hadron: unknown command or option '{s}' (try --help)\n", .{bad_arg}),
            error.UnknownFlag => try stderr_writer.writeAll("hadron: unknown flag (try --help)\n"),
            error.InvalidFlagValue => try stderr_writer.writeAll("hadron: invalid flag value\n"),
            error.UnexpectedArguments => try stderr_writer.writeAll("hadron: unexpected extra arguments\n"),
            error.MissingInputFile => try stderr_writer.writeAll("hadron: missing input .hir file path\n"),
            error.OutOfMemory => return error.OutOfMemory,
        }
        try stderr_writer.flush();
        return EXIT_CLI_IO;
    };
    defer parsed.deinit(gpa);

    return switch (parsed.cmd) {
        .help => blk: {
            try writeHelp(stdout_writer);
            try stdout_writer.flush();
            break :blk EXIT_OK;
        },
        .version => blk: {
            try writeVersion(stdout_writer);
            try stdout_writer.flush();
            break :blk EXIT_OK;
        },
        .verify, .format, .run => try handleVerifyOrRun(gpa, io, &parsed, stdout_writer, stderr_writer),
        .build => try handleBuild(gpa, io, &parsed, stdout_writer, stderr_writer),
        .explain => try handleExplain(gpa, io, &parsed, stdout_writer, stderr_writer),
        .schema => try handleSchema(&parsed, stdout_writer, stderr_writer),
        .targets => try handleTargets(&parsed, stdout_writer),
        .target_info => try handleTargetInfo(&parsed, stdout_writer, stderr_writer),
        .archive, .link => try handleArchiveOrLink(gpa, io, &parsed, stdout_writer, stderr_writer),
    };
}

test "cli command and flag parsing" {
    var p0 = try parseCliArgs(std.testing.allocator, &.{"hadron"});
    defer p0.deinit(std.testing.allocator);
    try std.testing.expectEqual(Command.help, p0.cmd);

    var p1 = try parseCliArgs(std.testing.allocator, &.{ "hadron", "verify", "--json", "foo.hir" });
    defer p1.deinit(std.testing.allocator);
    try std.testing.expectEqual(Command.verify, p1.cmd);
    try std.testing.expect(p1.json);
    try std.testing.expectEqualStrings("foo.hir", p1.file_path.?);

    var p2 = try parseCliArgs(std.testing.allocator, &.{
        "hadron", "run", "--engine=interpreter", "--func=sum", "--arg=i64:10", "--max-steps=500", "sum.hir",
    });
    defer p2.deinit(std.testing.allocator);
    try std.testing.expectEqual(Command.run, p2.cmd);
    try std.testing.expectEqualStrings("sum", p2.func_name);
    try std.testing.expectEqual(@as(?u64, 500), p2.max_steps);
    try std.testing.expectEqual(@as(usize, 1), p2.raw_args.items.len);

    var p4 = try parseCliArgs(std.testing.allocator, &.{ "hadron", "link", "--entry=go", "-o", "app", "a.o", "lib.a" });
    defer p4.deinit(std.testing.allocator);
    try std.testing.expectEqual(Command.link, p4.cmd);
    try std.testing.expectEqualStrings("go", p4.entry);
    try std.testing.expectEqual(2, p4.files.items.len);
    var p5 = try parseCliArgs(std.testing.allocator, &.{ "hadron", "archive", "--format=coff", "-o", "l.lib", "a.obj" });
    defer p5.deinit(std.testing.allocator);
    try std.testing.expectEqual(hadron.object.archive.Kind.coff, p5.archive_kind.?);
    try std.testing.expectError(error.InvalidFlagValue, parseCliArgs(std.testing.allocator, &.{ "hadron", "archive", "--format=zip", "a.o" }));
    try std.testing.expectError(error.MissingInputFile, parseCliArgs(std.testing.allocator, &.{ "hadron", "link", "-o", "app" }));
    try std.testing.expectError(error.UnknownFlag, parseCliArgs(std.testing.allocator, &.{ "hadron", "build", "--entry=go", "a.hir" }));

    try std.testing.expectError(error.UnknownCommand, parseCliArgs(std.testing.allocator, &.{ "hadron", "--unknown" }));
    try std.testing.expectError(error.MissingInputFile, parseCliArgs(std.testing.allocator, &.{ "hadron", "verify" }));

    var p3 = try parseCliArgs(std.testing.allocator, &.{
        "hadron", "build", "--emit=exe", "-o", "app", "--target=aarch64-apple-darwin", "-O2", "--linker=/usr/bin/cc", "main.hir",
    });
    defer p3.deinit(std.testing.allocator);
    try std.testing.expectEqual(Command.build, p3.cmd);
    try std.testing.expectEqual(EmitKind.exe, p3.emit_kind);
    try std.testing.expectEqualStrings("app", p3.output_path.?);
    try std.testing.expectEqual(@as(u32, 2), p3.opt_level);
    try std.testing.expectEqualStrings("/usr/bin/cc", p3.linker_exe.?);
}

test "cli build --emit=obj without external linker and --emit=exe end-to-end" {
    const builtin = @import("builtin");
    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const rel_dir = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    defer std.testing.allocator.free(rel_dir);

    const hir_path = try std.fmt.allocPrint(std.testing.allocator, "{s}/main.hir", .{rel_dir});
    defer std.testing.allocator.free(hir_path);
    const obj_path = try std.fmt.allocPrint(std.testing.allocator, "{s}/main.o", .{rel_dir});
    defer std.testing.allocator.free(obj_path);
    const exe_path = try std.fmt.allocPrint(std.testing.allocator, "{s}/main_app", .{rel_dir});
    defer std.testing.allocator.free(exe_path);

    try tmp.dir.writeFile(std.testing.io, .{
        .sub_path = "main.hir",
        .data =
        \\hir 0.1
        \\module @cli_build_test
        \\func @main() -> i32 [cc(c), export] {
        \\entry:
        \\    %r = const.i32 42
        \\    ret %r
        \\}
        ,
    });

    // 1. Object-only build with nonexistent --linker succeeds (proving linker/assembler never invoked).
    var p_obj = try parseCliArgs(std.testing.allocator, &.{
        "hadron", "build", "--emit=obj", "--json", "--linker=/nonexistent/hadron_bad_linker", "-o", obj_path, hir_path,
    });
    defer p_obj.deinit(std.testing.allocator);

    var out_obj: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_obj.deinit();
    var err_obj: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer err_obj.deinit();

    const code_obj = try handleBuild(std.testing.allocator, std.testing.io, &p_obj, &out_obj.writer, &err_obj.writer);
    try std.testing.expectEqual(EXIT_OK, code_obj);
    try std.testing.expect(std.mem.indexOf(u8, out_obj.written(), "\"invoked_external_tools\":[]") != null);

    const raw_obj = try readInputFileBounded(std.testing.allocator, std.testing.io, obj_path, 1 << 20);
    defer std.testing.allocator.free(raw_obj);
    try std.testing.expectEqual(@as(u32, 0xfeedfacf), std.mem.readInt(u32, raw_obj[0..4], .little));

    // 2. Executable build via platform link adapter and direct native execution (returns 42).
    var p_exe = try parseCliArgs(std.testing.allocator, &.{
        "hadron", "build", "--emit=exe", "--json", "-o", exe_path, hir_path,
    });
    defer p_exe.deinit(std.testing.allocator);

    var out_exe: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_exe.deinit();
    var err_exe: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer err_exe.deinit();

    const code_exe = try handleBuild(std.testing.allocator, std.testing.io, &p_exe, &out_exe.writer, &err_exe.writer);
    try std.testing.expectEqual(EXIT_OK, code_exe);

    const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{exe_path},
    });
    defer std.testing.allocator.free(run_res.stdout);
    defer std.testing.allocator.free(run_res.stderr);
    try std.testing.expect(run_res.term == .exited and run_res.term.exited == 42);
}

test "cli typed argument parsing and output formatting" {
    try std.testing.expectEqual(hadron.interp.value.RuntimeValue{ .i64_val = 42 }, try parseTypedArg("i64:42"));
    try std.testing.expectEqual(hadron.interp.value.RuntimeValue{ .bool_val = true }, try parseTypedArg("bool:true"));
    try std.testing.expectEqual(hadron.interp.value.RuntimeValue{ .i8_val = 0xff }, try parseTypedArg("i8:-1"));
    try std.testing.expectError(error.InvalidArgSpec, parseTypedArg("i8:999"));
    try std.testing.expectError(error.InvalidArgSpec, parseTypedArg("bad"));

    var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    try writeVersion(&out.writer);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "hadron " ++ hadron.version.compiler_version) != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "engines: interpreter") != null);
}

test "cli targets listing and invalid/unsupported --cpu and --features rejection" {
    var p_tgts = try parseCliArgs(std.testing.allocator, &.{ "hadron", "targets", "--json" });
    defer p_tgts.deinit(std.testing.allocator);
    var out_t: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_t.deinit();
    try std.testing.expectEqual(EXIT_OK, try handleTargets(&p_tgts, &out_t.writer));
    try std.testing.expect(std.mem.indexOf(u8, out_t.written(), "aarch64-apple-darwin") != null);
    try std.testing.expect(std.mem.indexOf(u8, out_t.written(), "x86_64-pc-windows-msvc") != null);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(std.testing.io, .{
        .sub_path = "id.hir",
        .data =
        \\hir 0.1
        \\module @cpu_neg
        \\func @f(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    ret %x
        \\}
        ,
    });
    const hir_path = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}/id.hir", .{tmp.sub_path});
    defer std.testing.allocator.free(hir_path);

    const bad_invocations = [_][]const []const u8{
        &.{ "hadron", "build", "--emit=obj", "--json", "--target=aarch64-apple-darwin", "--cpu=x86-64", hir_path },
        &.{ "hadron", "build", "--emit=obj", "--json", "--target=x86_64-unknown-linux-gnu", "--cpu=bogus-cpu", hir_path },
        &.{ "hadron", "build", "--emit=obj", "--json", "--target=x86_64-unknown-linux-gnu", "--features=+avx512f", hir_path },
    };
    for (bad_invocations) |argv| {
        var parsed = try parseCliArgs(std.testing.allocator, argv);
        defer parsed.deinit(std.testing.allocator);
        var out_w: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer out_w.deinit();
        var err_w: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer err_w.deinit();
        const code = try handleBuild(std.testing.allocator, std.testing.io, &parsed, &out_w.writer, &err_w.writer);
        try std.testing.expectEqual(EXIT_UNSUPPORTED, code);
        try std.testing.expect(std.mem.indexOf(u8, out_w.written(), "\"status\":\"unsupported\"") != null);
    }
}

test "cli explain and builds across O1/O2/O3/Os/Oz with vectorizer policies" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(std.testing.io, .{
        .sub_path = "opt.hir",
        .data =
        \\hir 0.1
        \\module @cli_explain
        \\func @f(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %m3 = mul %x, 3
        \\    %m5 = mul %x, 5
        \\    %s = add %m3, %m5
        \\    ret %s
        \\}
        \\func @vadd(%a: ptr<host>, %b: ptr<host>, %n: isize) -> void [cc(c), export] {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %pa = ptrindex.i32 %a, %i
        \\    %pb = ptrindex.i32 %b, %i
        \\    %va = load.i32 %pa [align(4)]
        \\    %vb = load.i32 %pb [align(4)]
        \\    %s = add %va, %vb
        \\    store %pa, %s [align(4)]
        \\    %ni = add %i, 1
        \\    jump lp(%ni)
        \\done:
        \\    ret
        \\}
        ,
    });
    const hir_path = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}/opt.hir", .{tmp.sub_path});
    defer std.testing.allocator.free(hir_path);
    const obj_path = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}/opt.o", .{tmp.sub_path});
    defer std.testing.allocator.free(obj_path);

    const ExplainCase = struct { opt: []const u8, label: []const u8, loops: []const u8, slp_or_egraph: []const u8 };
    const cases = [_]ExplainCase{
        .{ .opt = "--opt=O2", .label = "\"opt_level\":\"o2\"", .loops = "\"loops_vectorized\":1", .slp_or_egraph = "\"egraph_applied\":1" },
        .{ .opt = "--opt=O3", .label = "\"opt_level\":\"o3\"", .loops = "\"loops_vectorized\":1", .slp_or_egraph = "\"egraph_applied\":1" },
        .{ .opt = "--opt=Os", .label = "\"opt_level\":\"os\"", .loops = "\"loops_vectorized\":1", .slp_or_egraph = "\"egraph_applied\":1" },
        .{ .opt = "--opt=Oz", .label = "\"opt_level\":\"oz\"", .loops = "\"loops_vectorized\":0", .slp_or_egraph = "\"egraph_applied\":1" },
        .{ .opt = "--opt=O1", .label = "\"opt_level\":\"o1\"", .loops = "\"loops_vectorized\":1", .slp_or_egraph = "\"egraph_applied\":0" },
    };
    for (cases) |c| {
        var p_exp = try parseCliArgs(std.testing.allocator, &.{ "hadron", "explain", c.opt, "--target=aarch64-apple-darwin", "--json", hir_path });
        defer p_exp.deinit(std.testing.allocator);
        var out_e: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer out_e.deinit();
        var err_e: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer err_e.deinit();
        try std.testing.expectEqual(EXIT_OK, try handleExplain(std.testing.allocator, std.testing.io, &p_exp, &out_e.writer, &err_e.writer));
        const w = out_e.written();
        try std.testing.expect(std.mem.indexOf(u8, w, c.label) != null);
        try std.testing.expect(std.mem.indexOf(u8, w, c.loops) != null);
        try std.testing.expect(std.mem.indexOf(u8, w, c.slp_or_egraph) != null);
    }

    // Invalid feature toggles fail clearly instead of silently using a baseline.
    var p_bad = try parseCliArgs(std.testing.allocator, &.{ "hadron", "explain", "--opt=O2", "--target=aarch64-apple-darwin", "--features=-neon", "--json", hir_path });
    defer p_bad.deinit(std.testing.allocator);
    var out_bad: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_bad.deinit();
    var err_bad: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer err_bad.deinit();
    try std.testing.expectEqual(EXIT_UNSUPPORTED, try handleExplain(std.testing.allocator, std.testing.io, &p_bad, &out_bad.writer, &err_bad.writer));

    for ([_][]const u8{ "-O1", "-O2", "-O3", "-Os", "-Oz" }) |flag| {
        for ([_][]const u8{ "--target=aarch64-apple-darwin", "--target=x86_64-unknown-linux-gnu", "--target=x86_64-pc-windows-msvc" }) |tflag| {
            var p_b = try parseCliArgs(std.testing.allocator, &.{ "hadron", "build", flag, tflag, "--emit=obj", "-o", obj_path, hir_path });
            defer p_b.deinit(std.testing.allocator);
            var out_b: std.Io.Writer.Allocating = .init(std.testing.allocator);
            defer out_b.deinit();
            var err_b: std.Io.Writer.Allocating = .init(std.testing.allocator);
            defer err_b.deinit();
            try std.testing.expectEqual(EXIT_OK, try handleBuild(std.testing.allocator, std.testing.io, &p_b, &out_b.writer, &err_b.writer));
        }
    }

    // Unknown optimization spellings are rejected by the argument parser.
    try std.testing.expectError(error.InvalidFlagValue, parseCliArgs(std.testing.allocator, &.{ "hadron", "explain", "--opt=O9", hir_path }));
}

test "limits: every one has an option, and what exceeds one says which" {
    const gpa = std.testing.allocator;
    for (std.enums.values(hadron.limits.Limit)) |l| {
        const flag = try std.fmt.allocPrint(gpa, "{s}=77", .{limitFlag(l)});
        defer gpa.free(flag);
        var p = try parseCliArgs(gpa, &.{ "hadron", "verify", flag, "x.hir" });
        defer p.deinit(gpa);
        try std.testing.expectEqual(@as(u64, 77), p.limits.get(l));
    }
    for ([_][]const u8{ "--max-types=0", "--max-types=4294967296", "--max-types=x", "--max-nesting-depth=1025" }) |f|
        try std.testing.expectError(error.InvalidFlagValue, parseCliArgs(gpa, &.{ "hadron", "verify", f, "x.hir" }));
    for ([_][]const u8{ "--max-types", "--max-nothing=1" }) |f|
        try std.testing.expectError(error.UnknownFlag, parseCliArgs(gpa, &.{ "hadron", "verify", f, "x.hir" }));

    const path = "tests/fixtures/address_data.hir";
    for ([_][2][]const u8{ .{ "--max-input-bytes=100", "resource limit max_input_bytes (100) exceeded" }, .{ "--max-symbols=5", "resource limit max_symbols (5) exceeded" } }) |case| {
        for ([_][]const u8{ "verify", "build", "explain" }) |cmd| {
            var p = try parseCliArgs(gpa, &.{ "hadron", cmd, case[0], path });
            defer p.deinit(gpa);
            var out: std.Io.Writer.Allocating = .init(gpa);
            defer out.deinit();
            var err: std.Io.Writer.Allocating = .init(gpa);
            defer err.deinit();
            const code = switch (p.cmd) {
                .build => try handleBuild(gpa, std.testing.io, &p, &out.writer, &err.writer),
                .explain => try handleExplain(gpa, std.testing.io, &p, &out.writer, &err.writer),
                else => try handleVerifyOrRun(gpa, std.testing.io, &p, &out.writer, &err.writer),
            };
            try std.testing.expectEqual(EXIT_RESOURCE_LIMIT, code);
            try std.testing.expect(std.mem.indexOf(u8, err.written(), case[1]) != null);
        }
    }
}

test "schemas/capabilities.json agrees with implemented optimization levels and vectorizer width" {
    const bytes = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "schemas/capabilities.json", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(bytes);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, bytes, .{});
    defer parsed.deinit();
    // The file is installed with the SDK: its versions are those of this build.
    const v = hadron.version;
    const abi = std.fmt.comptimePrint("{d}.{d}", .{ v.abi_major, v.abi_minor });
    for ([_][2][]const u8{ .{ "compiler_version", v.compiler_version }, .{ "hir_format_version", v.hir_format_version }, .{ "c_abi_version", abi } }) |e|
        try std.testing.expectEqualStrings(e[1], parsed.value.object.get(e[0]).?.string);
    const targets = parsed.value.object.get("targets").?.array.items;
    try std.testing.expectEqual(@as(usize, 4), targets.len);
    const max_bits_expected: i64 = 128;
    for (targets) |t| {
        const triple = t.object.get("triple").?.string;
        const tgt = try hadron.target.descriptor.Target.fromTriple(triple);
        const engines = t.object.get("engines").?.object;
        // Every level the CLI and C ABI accept must be listed as supported, and vice versa.
        for ([_][]const u8{ "aot_o0", "aot_o1", "aot_o2", "aot_o3", "aot_os", "aot_oz" }) |key| {
            try std.testing.expectEqualStrings("supported", engines.get(key).?.string);
        }
        var lvl: u32 = 0;
        while (lvl <= 5) : (lvl += 1) try std.testing.expect(hadron.opt.pipeline.OptLevel.fromU32(lvl) != null);
        try std.testing.expect(hadron.opt.pipeline.OptLevel.fromU32(6) == null);
        // The advertised vectorizer width is exactly what the cost model selects for the baseline.
        const vec = t.object.get("vectorizer").?.object;
        // The levels with each vectorizer are exactly those of the level policy.
        for ([_][]const u8{ "loop", "slp" }) |kind| {
            var levels: std.ArrayList(u8) = .empty;
            defer levels.deinit(std.testing.allocator);
            for ([_]hadron.opt.pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |l| {
                const policy = hadron.opt.pipeline.LevelPolicy.forLevel(l);
                if (!(if (std.mem.eql(u8, kind, "loop")) policy.loop_vectorize else policy.slp_vectorize)) continue;
                if (levels.items.len > 0) try levels.append(std.testing.allocator, '_');
                try levels.appendSlice(std.testing.allocator, @tagName(l));
            }
            try std.testing.expectEqualStrings(levels.items, vec.get(kind).?.string);
        }
        try std.testing.expectEqual(max_bits_expected, vec.get("max_vector_bits").?.integer);
        const cm = hadron.target.cost.VectorCostModel.init(tgt, hadron.target.features.TargetFeatures.baselineFor(tgt));
        try std.testing.expectEqual(@as(u16, @intCast(max_bits_expected)), cm.max_vector_bits);
        if (tgt.arch == .x86_64) {
            // "avx2_256_width": "feature_gated" — AVX2 profiles vectorize at 256 bits (H05), never the baseline.
            try std.testing.expectEqualStrings("feature_gated", vec.get("avx2_256_width").?.string);
            const avx2 = try hadron.target.features.parseCpuAndFeatures(tgt, null, "+avx,+avx2");
            try std.testing.expectEqual(@as(u16, 256), hadron.target.cost.VectorCostModel.init(tgt, avx2).max_vector_bits);
            const avx_only = try hadron.target.features.parseCpuAndFeatures(tgt, null, "+avx");
            try std.testing.expectEqual(@as(u16, 128), hadron.target.cost.VectorCostModel.init(tgt, avx_only).max_vector_bits);
        } else {
            // NEON stays 128-bit.
            try std.testing.expect(vec.get("avx2_256_width") == null);
        }
    }
}
