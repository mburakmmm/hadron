//! M05P/P6.0a measurement contract: the `environment` block every benchmark report carries
//! (`schemas/bench_report.json`, `report_schema` = `hadron-bench-report/1`).
//!
//! Records what makes two measurements comparable or not: host, OS and version, CPU model and
//! logical CPU count, power source / low-power mode (macOS), frequency governor (Linux), CPU
//! pinning (Linux `Cpus_allowed_list`; macOS and Windows cannot pin and record `unpinned`), the
//! Hadron commit and whether the tree was dirty, and the versions of the external reference tools
//! (C compiler, `llc`, the Cranelift reference, QBE). A probe that cannot run records
//! `"unavailable"`; nothing is guessed. Development tool only: never a product dependency.
const std = @import("std");
const builtin = @import("builtin");

pub const report_schema = "hadron-bench-report/1";

pub const Env = struct {
    host: []const u8,
    os: []const u8,
    os_version: []const u8,
    cpu_model: []const u8,
    logical_cpus: usize,
    power: []const u8,
    governor: []const u8,
    pinning: []const u8,
    /// Host load when the report started, as a fraction of capacity: Linux/macOS 1-minute load
    /// average / logical CPUs, Windows processor LoadPercentage / 100.
    load: []const u8,
    hadron_commit: []const u8,
    hadron_dirty: bool,
    tool_cc: []const u8,
    tool_llc: []const u8,
    tool_cranelift_ref: []const u8,
    tool_qbe: []const u8,
};

pub const unavailable = "unavailable";

/// Windows processor load in percent: the smallest of three `LoadPercentage` samples 0.5 s apart.
/// Each sample is inflated by the WMI query itself; a persistent workload (a video encoder, a build)
/// shows in every sample, a query spike does not. Performance-counter names are localized.
const windows_load_ps = "$m = 100; foreach ($i in 1..3) { $l = (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average; if ($l -lt $m) { $m = $l }; Start-Sleep -Milliseconds 500 }; $m";

/// First non-empty line of a command's stdout (or stderr when stdout is empty), or null when the
/// command cannot be started or exits unsuccessfully (unless `any_exit`).
fn probe(arena: std.mem.Allocator, io: std.Io, argv: []const []const u8, any_exit: bool) ?[]const u8 {
    const res = std.process.run(arena, io, .{ .argv = argv }) catch return null;
    const ok = switch (res.term) {
        .exited => |c| c == 0 or any_exit,
        else => false,
    };
    if (!ok) return null;
    const src = if (std.mem.trim(u8, res.stdout, " \t\r\n").len != 0) res.stdout else res.stderr;
    var it = std.mem.splitScalar(u8, src, '\n');
    while (it.next()) |line| {
        const t = std.mem.trim(u8, line, " \t\r");
        if (t.len != 0) return t;
    }
    return null;
}

/// The line of `text` that starts with `key` (after trimming), with the key and a following
/// `:`/whitespace removed.
pub fn valueAfter(text: []const u8, key: []const u8) ?[]const u8 {
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        const t = std.mem.trim(u8, line, " \t\r");
        if (!std.mem.startsWith(u8, t, key)) continue;
        return std.mem.trim(u8, t[key.len..], " \t:");
    }
    return null;
}

/// The first line of `text` containing `needle`, trimmed.
pub fn lineContaining(text: []const u8, needle: []const u8) ?[]const u8 {
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        if (std.mem.indexOf(u8, line, needle) != null) return std.mem.trim(u8, line, " \t\r");
    }
    return null;
}

/// Reads to EOF with a streaming reader: procfs/sysfs files report size 0, so a size-based read
/// would return nothing.
fn readSmall(arena: std.mem.Allocator, io: std.Io, path: []const u8) ?[]const u8 {
    const f = std.Io.Dir.cwd().openFile(io, path, .{}) catch return null;
    defer f.close(io);
    var buf: [4096]u8 = undefined;
    var r = f.readerStreaming(io, &buf);
    return r.interface.allocRemaining(arena, .limited(1 << 20)) catch null;
}

/// Windows process setup for benchmarking. (1) Opts out of EcoQoS power throttling: Windows 11
/// throttles processes started from a non-interactive session (e.g. over SSH) to E-cores and low
/// frequency, which made every timing ~3x slower (P6.0a); children do not inherit the opt-out, so
/// the runtime driver repeats it. (2) Restricts the process (children inherit it) to the CPU mask
/// in `HADRON_BENCH_AFFINITY` (hex, e.g. `0x4`). Returns the affinity description, or null.
pub fn applyWindowsAffinity(arena: std.mem.Allocator, env: *const std.process.Environ.Map) !?[]const u8 {
    if (builtin.os.tag != .windows) return null;
    const pt = struct {
        const State = extern struct { version: u32, control_mask: u32, state_mask: u32 };
        extern "kernel32" fn SetProcessInformation(h: std.os.windows.HANDLE, class: c_int, info: *const anyopaque, size: u32) callconv(.winapi) std.os.windows.BOOL;
    };
    const st: pt.State = .{ .version = 1, .control_mask = 1, .state_mask = 0 }; // EXECUTION_SPEED off
    _ = pt.SetProcessInformation(std.os.windows.GetCurrentProcess(), 4, &st, @sizeOf(pt.State)); // ProcessPowerThrottling
    const txt = env.get("HADRON_BENCH_AFFINITY") orelse return null;
    const t = if (std.mem.startsWith(u8, txt, "0x")) txt[2..] else txt;
    const mask = std.fmt.parseInt(usize, t, 16) catch return error.InvalidArgument;
    if (mask == 0) return error.InvalidArgument;
    const k32 = struct {
        extern "kernel32" fn SetProcessAffinityMask(h: std.os.windows.HANDLE, mask: usize) callconv(.winapi) std.os.windows.BOOL;
    };
    if (k32.SetProcessAffinityMask(std.os.windows.GetCurrentProcess(), mask) == .FALSE) return error.AffinityFailed;
    return try std.fmt.allocPrint(arena, "affinity mask 0x{x}", .{mask});
}

/// `cc_argv` is the reference C compiler command prefix (e.g. `/usr/bin/cc` or `zig cc`).
pub fn collect(arena: std.mem.Allocator, io: std.Io, env: *const std.process.Environ.Map, cc_argv: []const []const u8) Env {
    var e: Env = .{
        .host = unavailable,
        .os = @tagName(builtin.os.tag),
        .os_version = unavailable,
        .cpu_model = unavailable,
        .logical_cpus = std.Thread.getCpuCount() catch 0,
        .power = unavailable,
        .governor = unavailable,
        .pinning = "unpinned",
        .load = unavailable,
        .hadron_commit = unavailable,
        .hadron_dirty = false,
        .tool_cc = unavailable,
        .tool_llc = unavailable,
        .tool_cranelift_ref = unavailable,
        .tool_qbe = unavailable,
    };
    switch (builtin.os.tag) {
        .macos => {
            if (probe(arena, io, &.{ "uname", "-n" }, false)) |h| e.host = h;
            if (probe(arena, io, &.{ "sw_vers", "-productVersion" }, false)) |v| e.os_version = v;
            if (probe(arena, io, &.{ "sysctl", "-n", "machdep.cpu.brand_string" }, false)) |m| e.cpu_model = m;
            // `pmset -g ps`: "Now drawing from 'AC Power'"; `pmset -g`: " lowpowermode 0|1".
            const src = probe(arena, io, &.{ "pmset", "-g", "ps" }, false);
            const all = std.process.run(arena, io, .{ .argv = &.{ "pmset", "-g" } }) catch null;
            const lpm: ?[]const u8 = if (all) |r| valueAfter(r.stdout, "lowpowermode") else null;
            if (src) |s| {
                const kind: []const u8 = if (std.mem.indexOf(u8, s, "AC Power") != null) "ac" else if (std.mem.indexOf(u8, s, "Battery") != null) "battery" else s;
                e.power = std.fmt.allocPrint(arena, "{s}, lowpowermode={s}", .{ kind, lpm orelse "unknown" }) catch unavailable;
            }
            e.pinning = "unpinned (macOS has no CPU affinity control)";
            // `vm.loadavg`: "{ 1.23 1.10 0.98 }".
            if (probe(arena, io, &.{ "sysctl", "-n", "vm.loadavg" }, false)) |l| {
                var it = std.mem.tokenizeAny(u8, l, "{ }");
                if (it.next()) |f| e.load = loadFraction(arena, f, e.logical_cpus);
            }
        },
        .linux => {
            // Every online CPU, not the affinity set (`taskset` narrows `getCpuCount`).
            if (readSmall(arena, io, "/proc/cpuinfo")) |ci| {
                var n: usize = 0;
                var it = std.mem.splitScalar(u8, ci, '\n');
                while (it.next()) |line| {
                    if (std.mem.startsWith(u8, line, "processor")) n += 1;
                }
                if (n != 0) e.logical_cpus = n;
            }
            if (probe(arena, io, &.{ "uname", "-n" }, false)) |h| e.host = h;
            if (readSmall(arena, io, "/proc/sys/kernel/osrelease")) |r| {
                const rel = std.mem.trim(u8, r, " \t\r\n");
                e.os_version = rel;
                if (std.ascii.findIgnoreCase(rel, "microsoft") != null) e.os = "linux-wsl2";
            }
            if (readSmall(arena, io, "/proc/cpuinfo")) |ci| {
                e.cpu_model = valueAfter(ci, "model name") orelse
                    (if (valueAfter(ci, "CPU part")) |p| std.fmt.allocPrint(arena, "arm implementer {s} part {s}", .{ valueAfter(ci, "CPU implementer") orelse "?", p }) catch unavailable else unavailable);
            }
            if (readSmall(arena, io, "/proc/loadavg")) |l| {
                var it = std.mem.tokenizeScalar(u8, l, ' ');
                if (it.next()) |f| e.load = loadFraction(arena, f, e.logical_cpus);
            }
            // A WSL2 VM does not see the Windows host's load (a stream or game there slows the
            // shared cores while /proc/loadavg stays near 0): take the larger of both, via interop.
            if (std.mem.eql(u8, e.os, "linux-wsl2")) {
                if (probe(arena, io, &.{ "powershell.exe", "-NoProfile", "-Command", windows_load_ps }, false)) |hl| {
                    const host = loadFraction(arena, hl, 100);
                    const a_ = std.fmt.parseFloat(f64, e.load) catch 0;
                    const b_ = std.fmt.parseFloat(f64, host) catch 0;
                    e.load = std.fmt.allocPrint(arena, "{s} (vm {s}, windows host {s})", .{ if (b_ > a_) host else e.load, e.load, host }) catch e.load;
                }
            }
            if (readSmall(arena, io, "/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor")) |g| e.governor = std.mem.trim(u8, g, " \t\r\n");
            if (readSmall(arena, io, "/proc/self/status")) |st| {
                if (valueAfter(st, "Cpus_allowed_list")) |l| {
                    const all_cpus = std.fmt.allocPrint(arena, "0-{d}", .{e.logical_cpus -| 1}) catch "";
                    e.pinning = if (std.mem.eql(u8, l, all_cpus)) "unpinned" else std.fmt.allocPrint(arena, "cpus {s}", .{l}) catch unavailable;
                }
            }
        },
        .windows => {
            if (env.get("COMPUTERNAME")) |h| e.host = h;
            if (probe(arena, io, &.{ "cmd", "/c", "ver" }, false)) |v| e.os_version = v;
            if (probe(arena, io, &.{ "powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_Processor).Name" }, false)) |m| e.cpu_model = m;
            if (probe(arena, io, &.{ "powercfg", "/getactivescheme" }, false)) |p| e.power = std.fmt.allocPrint(arena, "{s}; EcoQoS throttling opted out", .{p}) catch p;
            if (probe(arena, io, &.{ "powershell", "-NoProfile", "-Command", windows_load_ps }, false)) |l|
                e.load = loadFraction(arena, l, 100);
            e.pinning = if (env.get("HADRON_BENCH_AFFINITY")) |m| std.fmt.allocPrint(arena, "affinity mask {s}", .{m}) catch unavailable else "unpinned (set HADRON_BENCH_AFFINITY)";
        },
        else => {},
    }
    // A copied benchmark binary run outside the checkout gets its commit from the caller.
    if (env.get("HADRON_BENCH_COMMIT")) |c| {
        e.hadron_commit = c;
    } else if (probe(arena, io, &.{ "git", "rev-parse", "HEAD" }, false)) |c| e.hadron_commit = c;
    if (std.process.run(arena, io, .{ .argv = &.{ "git", "status", "--porcelain", "--untracked-files=no" } })) |r| {
        e.hadron_dirty = std.mem.trim(u8, r.stdout, " \t\r\n").len != 0;
    } else |_| {}
    if (cc_argv.len != 0) {
        var argv: std.ArrayList([]const u8) = .empty;
        argv.appendSlice(arena, cc_argv) catch {};
        argv.append(arena, "--version") catch {};
        if (probe(arena, io, argv.items, false)) |v| e.tool_cc = v;
    }
    const llc = env.get("HADRON_BENCH_LLVM_LLC") orelse env.get("HADRON_BENCH_LLC") orelse "llc";
    if (probe(arena, io, &.{ llc, "--version" }, false)) |_| {
        const r = std.process.run(arena, io, .{ .argv = &.{ llc, "--version" } }) catch null;
        if (r) |rr| e.tool_llc = lineContaining(rr.stdout, "LLVM version") orelse unavailable;
    }
    if (env.get("HADRON_BENCH_CRANELIFT")) |p| {
        e.tool_cranelift_ref = if (probe(arena, io, &.{ p, "--version" }, true)) |v| v else unavailable;
    } else if (readSmall(arena, io, "benchmarks/cranelift_ref/Cargo.lock")) |lock| {
        // The pinned reference: record the locked cranelift-codegen version (built or not).
        if (std.mem.indexOf(u8, lock, "name = \"cranelift-codegen\"")) |i| {
            if (valueAfter(lock[i..], "version")) |v| e.tool_cranelift_ref = std.fmt.allocPrint(arena, "cranelift-codegen {s} (benchmarks/cranelift_ref)", .{std.mem.trim(u8, v, "= \"")}) catch unavailable;
        }
    }
    const qbe = env.get("HADRON_BENCH_QBE") orelse "qbe";
    // `qbe -h` prints its usage ("qbe [OPTIONS] {file.ssa, -}") and exits non-zero.
    if (probe(arena, io, &.{ qbe, "-h" }, true)) |u| {
        if (std.mem.indexOf(u8, u, "qbe") != null and std.mem.indexOf(u8, u, "ssa") != null) e.tool_qbe = qbe;
    }
    return e;
}

/// `value / divisor` with two decimals, or "unavailable".
pub fn loadFraction(arena: std.mem.Allocator, value: []const u8, divisor: usize) []const u8 {
    const v = std.fmt.parseFloat(f64, std.mem.trim(u8, value, " \t\r\n")) catch return unavailable;
    if (divisor == 0) return unavailable;
    return std.fmt.allocPrint(arena, "{d:.2}", .{v / @as(f64, @floatFromInt(divisor))}) catch unavailable;
}

fn writeStr(w: *std.Io.Writer, s: []const u8) !void {
    try std.json.Stringify.encodeJsonString(s, .{}, w);
}

/// Writes `"report_schema": ..., "environment": { ... }` (no trailing comma).
pub fn writeJson(w: *std.Io.Writer, e: Env, indent: []const u8) !void {
    try w.print("{s}\"report_schema\": \"{s}\",\n{s}\"environment\": {{ \"host\": ", .{ indent, report_schema, indent });
    try writeStr(w, e.host);
    inline for (.{ "os", "os_version", "cpu_model" }) |f| {
        try w.writeAll(", \"" ++ f ++ "\": ");
        try writeStr(w, @field(e, f));
    }
    try w.print(", \"logical_cpus\": {d}", .{e.logical_cpus});
    inline for (.{ "power", "governor", "pinning", "load", "hadron_commit" }) |f| {
        try w.writeAll(", \"" ++ f ++ "\": ");
        try writeStr(w, @field(e, f));
    }
    try w.print(", \"hadron_dirty\": {}, \"tools\": {{ \"cc\": ", .{e.hadron_dirty});
    try writeStr(w, e.tool_cc);
    try w.writeAll(", \"llc\": ");
    try writeStr(w, e.tool_llc);
    try w.writeAll(", \"cranelift_ref\": ");
    try writeStr(w, e.tool_cranelift_ref);
    try w.writeAll(", \"qbe\": ");
    try writeStr(w, e.tool_qbe);
    try w.writeAll(" } }");
}

// ---------------------------------------------------------------------------------------------

const testing = std.testing;

/// The `required` names of `schema.$defs.<def>` (the schema is the single source of the contract).
pub fn schemaRequired(arena: std.mem.Allocator, schema: std.json.Value, def: []const u8) ![]const []const u8 {
    const d = schema.object.get("$defs").?.object.get(def) orelse return error.MissingDef;
    var out: std.ArrayList([]const u8) = .empty;
    for (d.object.get("required").?.array.items) |v| try out.append(arena, v.string);
    return out.items;
}

test "P6.0a bench environment: collected block parses and carries every field the schema requires" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    var envmap = std.process.Environ.Map.init(a);
    const e = collect(a, testing.io, &envmap, &.{});
    try testing.expect(e.logical_cpus > 0);
    var aw: std.Io.Writer.Allocating = .init(a);
    try aw.writer.writeAll("{\n");
    try writeJson(&aw.writer, e, "  ");
    try aw.writer.writeAll("\n}\n");
    const doc = try std.json.parseFromSliceLeaky(std.json.Value, a, aw.written(), .{});
    try testing.expectEqualStrings(report_schema, doc.object.get("report_schema").?.string);

    const schema_src = try std.Io.Dir.cwd().readFileAlloc(testing.io, "schemas/bench_report.json", a, .limited(1 << 20));
    const schema = try std.json.parseFromSliceLeaky(std.json.Value, a, schema_src, .{});
    const envo = doc.object.get("environment").?.object;
    for (try schemaRequired(a, schema, "environment")) |k| {
        if (envo.get(k) == null) {
            std.debug.print("environment lacks schema-required {s}\n", .{k});
            return error.TestUnexpectedResult;
        }
    }
    for (try schemaRequired(a, schema, "tools")) |k| try testing.expect(envo.get("tools").?.object.get(k) != null);
}

test "P6.0a bench environment: probe parsers" {
    const ci = "processor\t: 0\nvendor_id\t: GenuineIntel\nmodel name\t: 12th Gen Intel(R) Core(TM) i5-12450H\n";
    try testing.expectEqualStrings("12th Gen Intel(R) Core(TM) i5-12450H", valueAfter(ci, "model name").?);
    try testing.expectEqualStrings("0-3,6", valueAfter("Name:\tx\nCpus_allowed_list:\t0-3,6\n", "Cpus_allowed_list").?);
    try testing.expect(valueAfter(ci, "CPU part") == null);
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    try testing.expectEqualStrings("0.53", loadFraction(ar.allocator(), "53\r\n", 100));
    try testing.expectEqualStrings("0.25", loadFraction(ar.allocator(), "2.00", 8));
    try testing.expectEqualStrings(unavailable, loadFraction(ar.allocator(), "x", 8));
    try testing.expectEqualStrings("Homebrew LLVM version 21.1.0", lineContaining("LLVM (http://llvm.org/):\n  Homebrew LLVM version 21.1.0\n  Optimized build.\n", "LLVM version").?);
}
