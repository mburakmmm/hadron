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
    engine: []const u8 = "interpreter",
    target_triple: ?[]const u8 = null,
    cpu: ?[]const u8 = null,
    features: ?[]const u8 = null,
    linker_exe: ?[]const u8 = null,
    sysroot: ?[]const u8 = null,
    func_name: []const u8 = "main",
    max_steps: ?u64 = null,
    op_filter: ?[]const u8 = null,
    raw_args: std.ArrayList([]const u8) = .empty,
    link_inputs: std.ArrayList([]const u8) = .empty,

    fn deinit(self: *ParsedArgs, allocator: std.mem.Allocator) void {
        self.raw_args.deinit(allocator);
        self.link_inputs.deinit(allocator);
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
            } else {
                return error.InvalidFlagValue;
            }
        } else if (std.mem.startsWith(u8, a, "--linker=")) {
            res.linker_exe = a["--linker=".len..];
        } else if (std.mem.startsWith(u8, a, "--sysroot=")) {
            res.sysroot = a["--sysroot=".len..];
        } else if (std.mem.startsWith(u8, a, "--link-input=")) {
            try res.link_inputs.append(allocator, a["--link-input=".len..]);
        } else if (std.mem.startsWith(u8, a, "--max-steps=")) {
            res.max_steps = std.fmt.parseInt(u64, a["--max-steps=".len..], 10) catch return error.InvalidFlagValue;
        } else if (std.mem.startsWith(u8, a, "--arg=")) {
            try res.raw_args.append(allocator, a["--arg=".len..]);
        } else if (std.mem.startsWith(u8, a, "-")) {
            return error.UnknownFlag;
        } else {
            if (res.file_path != null) return error.UnexpectedArguments;
            res.file_path = a;
        }
    }

    switch (cmd) {
        .help, .version => if (res.file_path != null) return error.UnexpectedArguments,
        .verify, .format, .run, .build, .explain => if (res.file_path == null) return error.MissingInputFile,
        .schema, .targets, .target_info => if (res.file_path != null) return error.UnexpectedArguments,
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
        \\      --cpu=<name>                               Target CPU profile (e.g. generic, apple-m1, x86-64-v2)
        \\      --features=<+f,-f,...>                     Target ISA feature toggles
        \\      -O0, -O1, -O2                              Optimization level (O0 baseline, O1 scalar, O2 scalar subset)
        \\      --linker=<path>                            Explicit platform linker executable
        \\      --sysroot=<path>                           Explicit SDK/sysroot for linking
        \\      --link-input=<path>                        Additional object/archive/C input for link
        \\      --json                                     Structured JSON output
        \\  explain [--opt=O1|O2] [--target=...] [--json] <file.hir>  Show optimizer metrics and pass remarks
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
        "hadron {s} (hir {s}, c-abi {d}.{d}, engines: interpreter, aot-o0/o1/o2-scalar(aarch64-macos,aarch64-linux,x86_64-linux,x86_64-windows); jit/nfe/gpu: unsupported)\n",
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

fn writeRuntimeValueJson(w: *std.Io.Writer, rv: hadron.interp.value.RuntimeValue) !void {
    switch (rv) {
        .bool_val => |b| try w.print("{{\"type\":\"bool\",\"value\":{}}}", .{b}),
        .i8_val => |v| try w.print("{{\"type\":\"i8\",\"value\":{d}}}", .{v}),
        .i16_val => |v| try w.print("{{\"type\":\"i16\",\"value\":{d}}}", .{v}),
        .i32_val => |v| try w.print("{{\"type\":\"i32\",\"value\":{d}}}", .{v}),
        .i64_val => |v| try w.print("{{\"type\":\"i64\",\"value\":{d}}}", .{v}),
        .isize_val => |v| try w.print("{{\"type\":\"isize\",\"value\":{d}}}", .{v}),
        .f32_bits => |b| try w.print("{{\"type\":\"f32\",\"bits\":\"0x{x:0>8}\"}}", .{b}),
        .f64_bits => |b| try w.print("{{\"type\":\"f64\",\"bits\":\"0x{x:0>16}\"}}", .{b}),
        .ptr_val => |p| try w.print("{{\"type\":\"ptr\",\"addr\":\"0x{x}\",\"provenance\":{}}}", .{ p.addr, p.has_provenance }),
        .fnptr_val => |fp| try w.print("{{\"type\":\"fnptr\",\"func_idx\":{d}}}", .{fp.func_idx}),
    }
}

fn writeRuntimeValueText(w: *std.Io.Writer, rv: hadron.interp.value.RuntimeValue) !void {
    switch (rv) {
        .bool_val => |b| try w.print("bool:{}", .{b}),
        .i8_val => |v| try w.print("i8:{d}", .{v}),
        .i16_val => |v| try w.print("i16:{d}", .{v}),
        .i32_val => |v| try w.print("i32:{d}", .{v}),
        .i64_val => |v| try w.print("i64:{d}", .{v}),
        .isize_val => |v| try w.print("isize:{d}", .{v}),
        .f32_bits => |b| try w.print("f32:0x{x:0>8}", .{b}),
        .f64_bits => |b| try w.print("f64:0x{x:0>16}", .{b}),
        .ptr_val => |p| try w.print("ptr:0x{x}", .{p.addr}),
        .fnptr_val => |fp| try w.print("fnptr:{d}", .{fp.func_idx}),
    }
}

fn readInputFileBounded(allocator: std.mem.Allocator, io: std.Io, path: []const u8, max_bytes: u64) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(@intCast(max_bytes)));
}

fn handleVerifyOrRun(
    allocator: std.mem.Allocator,
    io: std.Io,
    parsed: *const ParsedArgs,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) !u8 {
    const limits: hadron.limits.ResourceLimits = .{};
    const path = parsed.file_path.?;

    const source = readInputFileBounded(allocator, io, path, limits.max_input_bytes) catch |err| {
        const exit_code: u8 = if (err == error.StreamTooLong) EXIT_RESOURCE_LIMIT else EXIT_CLI_IO;
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: failed to read '{s}': {s}\n", .{ path, @errorName(err) });
            try stderr.flush();
        }
        return exit_code;
    };
    defer allocator.free(source);

    var ctx = hadron.context.Context.init(allocator, limits);
    defer ctx.deinit() catch {};

    var diags = hadron.diag.DiagnosticBag.init(allocator, limits.max_diagnostics);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, source, &diags) catch |err| {
        const code: u8 = switch (err) {
            error.UnsupportedCapability, error.UnsupportedVersion => EXIT_UNSUPPORTED,
            error.ResourceLimitExceeded, error.IdOverflow => EXIT_RESOURCE_LIMIT,
            else => EXIT_INVALID_IR,
        };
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
                try stdout.print("resource_limit: {s} ({d} steps)\n", .{ @tagName(rl), outcome.steps_executed });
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

fn handleBuild(
    allocator: std.mem.Allocator,
    io: std.Io,
    parsed: *const ParsedArgs,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) !u8 {
    const level = hadron.opt.pipeline.OptLevel.fromU32(parsed.opt_level) orelse {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"only optimization levels O0, O1, and O2 (scalar subset) are supported in M04\"}\n");
            try stdout.flush();
        } else {
            try stderr.writeAll("hadron: only -O0, -O1, and -O2 (scalar subset) optimization levels are supported in M04\n");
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

    const limits: hadron.limits.ResourceLimits = .{};
    const in_path = parsed.file_path.?;
    const source = readInputFileBounded(allocator, io, in_path, limits.max_input_bytes) catch |err| {
        const exit_code: u8 = if (err == error.StreamTooLong) EXIT_RESOURCE_LIMIT else EXIT_CLI_IO;
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"io\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: failed to read '{s}': {s}\n", .{ in_path, @errorName(err) });
            try stderr.flush();
        }
        return exit_code;
    };
    defer allocator.free(source);

    var ctx = hadron.context.Context.init(allocator, limits);
    defer ctx.deinit() catch {};

    var diags = hadron.diag.DiagnosticBag.init(allocator, limits.max_diagnostics);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, source, &diags) catch |err| {
        const code: u8 = switch (err) {
            error.UnsupportedCapability, error.UnsupportedVersion => EXIT_UNSUPPORTED,
            error.ResourceLimitExceeded, error.IdOverflow => EXIT_RESOURCE_LIMIT,
            else => EXIT_INVALID_IR,
        };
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

    if (level != .o0) {
        _ = hadron.opt.pipeline.run(allocator, &mod, tgt, level, null) catch {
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
        .{ .opt_level = @backingInt(level) },
    ) catch |err| {
        const exit_code: u8 = switch (err) {
            error.UnsupportedTarget, error.UnsupportedInstruction, error.UnsupportedAbiSignature => EXIT_UNSUPPORTED,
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
            try stdout.writeAll("{\"ok\":false,\"status\":\"unsupported\",\"message\":\"only optimization levels O0, O1, and O2 (scalar subset) are supported in M04\"}\n");
            try stdout.flush();
        } else {
            try stderr.writeAll("hadron: only O0, O1, and O2 (scalar subset) optimization levels are supported in M04\n");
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

    const limits: hadron.limits.ResourceLimits = .{};
    const in_path = parsed.file_path.?;
    const source = readInputFileBounded(allocator, io, in_path, limits.max_input_bytes) catch |err| {
        const exit_code: u8 = if (err == error.StreamTooLong) EXIT_RESOURCE_LIMIT else EXIT_CLI_IO;
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"io\",\"error\":");
            try writeJsonString(stdout, @errorName(err));
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try stderr.print("hadron: failed to read '{s}': {s}\n", .{ in_path, @errorName(err) });
            try stderr.flush();
        }
        return exit_code;
    };
    defer allocator.free(source);

    var ctx = hadron.context.Context.init(allocator, limits);
    defer ctx.deinit() catch {};
    var diags = hadron.diag.DiagnosticBag.init(allocator, limits.max_diagnostics);
    defer diags.deinit();

    var mod = hadron.hir.parser.parse(&ctx, source, &diags) catch {
        if (parsed.json) {
            try stdout.writeAll("{\"ok\":false,\"stage\":\"parse\",\"diagnostics\":");
            try writeDiagnosticsJsonArray(stdout, &diags);
            try stdout.writeAll("}\n");
            try stdout.flush();
        } else {
            try writeDiagnosticsText(stderr, &diags);
            try stderr.flush();
        }
        return EXIT_INVALID_IR;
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

    var rl = hadron.opt.budget.RemarkLog.init(allocator, 128);
    defer rl.deinit();

    const metrics = hadron.opt.pipeline.run(allocator, &mod, tgt, level, &rl) catch |err| {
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
            "{{\"ok\":true,\"target\":\"{s}\",\"opt_level\":\"{s}\",\"metrics\":{{\"rounds\":{d},\"changed\":{},\"budget_exhausted\":{},\"rewrites\":{d},\"egraph_applied\":{d},\"remarks_applied\":{d},\"remarks_missed\":{d},\"dropped_remarks\":{d}}},\"remarks\":[",
            .{
                tgt.canonical_triple,
                metrics.opt_level.label(),
                metrics.rounds_executed,
                metrics.any_changed,
                metrics.budget_exhausted,
                metrics.total_rewrites,
                metrics.egraph_applied,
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
        try stdout.print("explain target={s} opt={s} rounds={d} rewrites={d} egraph={d} applied={d} missed={d}\n", .{
            tgt.canonical_triple,
            metrics.opt_level.label(),
            metrics.rounds_executed,
            metrics.total_rewrites,
            metrics.egraph_applied,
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
                "{{\"triple\":\"{s}\",\"arch\":\"{s}\",\"os\":\"{s}\",\"abi\":\"{s}\",\"object_format\":\"{s}\",\"aot_object\":\"o0,o1,o2-scalar\",\"interpreter\":\"verified\"}}",
                .{ t.canonical_triple, @tagName(t.arch), @tagName(t.os), @tagName(t.abi), @tagName(t.object_format) },
            );
        }
        try stdout.writeAll("]}\n");
    } else {
        for (list) |t| {
            try stdout.print("{s}\t({s}/{s}/{s}/{s})\taot=o0,o1,o2-scalar\tinterp=verified\n", .{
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
        (tgt.arch == .x86_64 and ((tgt.abi == .sysv and tgt.object_format == .elf) or (tgt.abi == .win64 and tgt.object_format == .coff)))) "o0,o1,o2-scalar" else "unsupported";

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
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "hadron 0.1.0-dev") != null);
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
        &.{ "hadron", "build", "--emit=obj", "--json", "--target=x86_64-unknown-linux-gnu", "--features=+avx2", hir_path },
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

test "cli explain and -O2 scalar vs -O3 unsupported" {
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
        ,
    });
    const hir_path = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}/opt.hir", .{tmp.sub_path});
    defer std.testing.allocator.free(hir_path);
    const obj_path = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}/opt.o", .{tmp.sub_path});
    defer std.testing.allocator.free(obj_path);

    var p_exp = try parseCliArgs(std.testing.allocator, &.{ "hadron", "explain", "--opt=O2", "--json", hir_path });
    defer p_exp.deinit(std.testing.allocator);
    var out_e: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_e.deinit();
    var err_e: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer err_e.deinit();
    try std.testing.expectEqual(EXIT_OK, try handleExplain(std.testing.allocator, std.testing.io, &p_exp, &out_e.writer, &err_e.writer));
    try std.testing.expect(std.mem.indexOf(u8, out_e.written(), "\"opt_level\":\"o2-scalar\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, out_e.written(), "\"egraph_applied\":1") != null);

    var p_o2 = try parseCliArgs(std.testing.allocator, &.{ "hadron", "build", "-O2", "--emit=obj", "-o", obj_path, hir_path });
    defer p_o2.deinit(std.testing.allocator);
    var out_b: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_b.deinit();
    var err_b: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer err_b.deinit();
    try std.testing.expectEqual(EXIT_OK, try handleBuild(std.testing.allocator, std.testing.io, &p_o2, &out_b.writer, &err_b.writer));

    var p_o3 = try parseCliArgs(std.testing.allocator, &.{ "hadron", "build", "-O3", "--emit=obj", "--json", "-o", obj_path, hir_path });
    defer p_o3.deinit(std.testing.allocator);
    var out_3: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out_3.deinit();
    var err_3: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer err_3.deinit();
    try std.testing.expectEqual(EXIT_UNSUPPORTED, try handleBuild(std.testing.allocator, std.testing.io, &p_o3, &out_3.writer, &err_3.writer));
}
