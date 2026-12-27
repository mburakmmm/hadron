//! L01: static archives (`ar`), read and written here without a platform tool.
//!
//! Three forms, one per object format: GNU/SysV for ELF, BSD as Apple writes it for Mach-O, and the
//! library form of Microsoft for COFF. The output depends on names and contents alone: owner, group
//! and time are zero and the mode is 644. The symbol index lists what the members define, so that a
//! linker finds the member for a name without opening the others.
const std = @import("std");
const elf_read = @import("elf_read.zig");

pub const Kind = enum { gnu, darwin, coff };

pub const Error = error{
    NotArchive,
    /// A form that is valid but not read here: thin archives.
    Unsupported,
    Malformed,
    /// A name that no archive can hold, or a member object that cannot be read.
    InvalidMember,
    TooLarge,
    OutOfMemory,
};

pub const Member = struct {
    name: []const u8,
    data: []const u8,
};

pub const IndexEntry = struct {
    symbol: []const u8,
    member: u32,
};

pub const Archive = struct {
    kind: Kind,
    members: []Member,
    /// In the order of the archive.
    index: []IndexEntry,
    has_index: bool,
};

pub const Limits = struct {
    max_members: u32 = 1 << 20,
    max_symbols: u32 = 1 << 24,
};

const magic = "!<arch>\n";
const header_len = 60;

// ---- symbols of one object ----

fn int(comptime T: type, bytes: []const u8, at: usize) T {
    return std.mem.readInt(T, bytes[at..][0..@sizeOf(T)], .little);
}

fn part(bytes: []const u8, start: u64, len: u64) Error![]const u8 {
    const end = std.math.add(u64, start, len) catch return error.Malformed;
    if (end > bytes.len) return error.Malformed;
    return bytes[@intCast(start)..@intCast(end)];
}

fn string(table: []const u8, at: u64) Error![]const u8 {
    if (at >= table.len) return error.Malformed;
    const end = std.mem.indexOfScalarPos(u8, table, @intCast(at), 0) orelse return error.Malformed;
    return table[@intCast(at)..end];
}

/// The names other objects can link against, in the order of the symbol table. None for data that
/// is no object of a known format.
pub fn definedSymbols(arena: std.mem.Allocator, object: []const u8) Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    if (elf_read.isElf(object)) {
        const o = elf_read.parse(arena, object) catch |e| return if (e == error.OutOfMemory) error.OutOfMemory else error.InvalidMember;
        for (o.symbols) |s| if (s.binding != .local and s.place != .undefined) try out.append(arena, s.name);
    } else if (object.len >= 4 and int(u32, object, 0) == 0xfeed_facf) {
        machoSymbols(arena, object, &out) catch |e| return if (e == error.OutOfMemory) error.OutOfMemory else error.InvalidMember;
    } else if (object.len >= 20 and (int(u16, object, 0) == 0x8664 or int(u16, object, 0) == 0xaa64)) {
        coffSymbols(arena, object, &out) catch |e| return if (e == error.OutOfMemory) error.OutOfMemory else error.InvalidMember;
    }
    return out.items;
}

fn machoSymbols(arena: std.mem.Allocator, o: []const u8, out: *std.ArrayList([]const u8)) Error!void {
    if (o.len < 32) return error.Malformed;
    const n_cmds = int(u32, o, 16);
    var rest = try part(o, 32, int(u32, o, 20));
    for (0..n_cmds) |_| {
        if (rest.len < 8) return error.Malformed;
        const size = int(u32, rest, 4);
        if (size < 8 or size > rest.len) return error.Malformed;
        if (int(u32, rest, 0) == 2) { // LC_SYMTAB
            if (size < 24) return error.Malformed;
            const count = int(u32, rest, 12);
            const table = try part(o, int(u32, rest, 8), @as(u64, count) * 16);
            const strings = try part(o, int(u32, rest, 16), int(u32, rest, 20));
            for (0..count) |i| {
                const e = table[i * 16 ..][0..16];
                const kind = e[4];
                if (kind & 0xe0 != 0 or kind & 1 == 0) continue; // debugging entries, local names
                // Undefined, unless it has a size: then it is common storage.
                if (kind & 0x0e == 0 and int(u64, e, 8) == 0) continue;
                try out.append(arena, try string(strings, int(u32, e, 0)));
            }
        }
        rest = rest[size..];
    }
}

fn coffSymbols(arena: std.mem.Allocator, o: []const u8, out: *std.ArrayList([]const u8)) Error!void {
    const at = int(u32, o, 8);
    const count = int(u32, o, 12);
    if (count == 0) return;
    const table = try part(o, at, @as(u64, count) * 18);
    const strings_at = @as(u64, at) + @as(u64, count) * 18;
    const size = int(u32, try part(o, strings_at, 4), 0);
    const strings = try part(o, strings_at, @max(4, size));
    var i: u64 = 0;
    while (i < count) {
        const e = table[@intCast(i * 18)..][0..18];
        i += 1 + @as(u64, e[17]);
        if (i > count) return error.Malformed;
        const section = int(i16, e, 12);
        const external = e[16] == 2 or e[16] == 105; // external, weak external
        if (!external or (section == 0 and int(u32, e, 8) == 0 and e[16] == 2)) continue;
        const name = if (int(u32, e, 0) == 0) name: {
            const off = int(u32, e, 4);
            if (off < 4) return error.Malformed;
            break :name try string(strings, off);
        } else e[0 .. std.mem.indexOfScalar(u8, e[0..8], 0) orelse 8];
        try out.append(arena, name);
    }
}

// ---- writer ----

fn header(gpa: std.mem.Allocator, out: *std.ArrayList(u8), name: []const u8, mode: []const u8, size: u64) Error!void {
    if (size > 9_999_999_999) return error.TooLarge;
    var buf: [header_len]u8 = @splat(' ');
    @memcpy(buf[0..name.len], name);
    buf[16] = '0';
    buf[28] = '0';
    buf[34] = '0';
    @memcpy(buf[40..][0..mode.len], mode);
    _ = std.fmt.bufPrint(buf[48..58], "{d}", .{size}) catch return error.TooLarge;
    buf[58] = '`';
    buf[59] = '\n';
    try out.appendSlice(gpa, &buf);
}

fn number(gpa: std.mem.Allocator, out: *std.ArrayList(u8), comptime T: type, v: u64, endian: std.builtin.Endian) Error!void {
    var buf: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &buf, std.math.cast(T, v) orelse return error.TooLarge, endian);
    try out.appendSlice(gpa, &buf);
}

fn padded(n: u64, a: u64) u64 {
    return std.mem.alignForward(u64, n, a);
}

/// Bytes of the name Apple's form keeps behind the header at `at`: the contents start at a multiple
/// of 8, as Mach-O objects need, and the name ends in at least one zero.
fn darwinName(at: u64, name: usize) u64 {
    return padded(at + header_len + name + 1, 8) - at - header_len;
}

/// An archive of `members` in the given order. The caller owns the result.
pub fn write(gpa: std.mem.Allocator, kind: Kind, members: []const Member) Error![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var symbols: std.ArrayList(IndexEntry) = .empty;
    var names_len: u64 = 0;
    for (members, 0..) |m, i| {
        if (m.name.len == 0 or std.mem.indexOfAny(u8, m.name, "/\n\x00") != null) return error.InvalidMember;
        for (try definedSymbols(arena, m.data)) |s| {
            try symbols.append(arena, .{ .symbol = s, .member = std.math.cast(u32, i) orelse return error.TooLarge });
            names_len += s.len + 1;
        }
    }
    if (kind == .coff and members.len > std.math.maxInt(u16)) return error.TooLarge;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.appendSlice(gpa, magic);
    const at = try arena.alloc(u64, members.len);
    if (kind == .darwin) {
        const sorted = try arena.dupe(IndexEntry, symbols.items);
        std.mem.sort(IndexEntry, sorted, {}, bySymbol);
        const strings = padded(names_len, 8);
        const index_name = darwinName(magic.len, "__.SYMDEF".len + 7);
        const index_len = index_name + 8 + 8 * @as(u64, sorted.len) + strings;
        var pos = magic.len + header_len + index_len;
        for (members, at) |m, *a| {
            a.* = pos;
            pos += header_len + darwinName(pos, m.name.len) + padded(m.data.len, 8);
        }
        var buf: [16]u8 = undefined;
        try header(gpa, &out, std.fmt.bufPrint(&buf, "#1/{d}", .{index_name}) catch unreachable, "100644", index_len);
        // A name defined twice may be found under either member, so the index does not claim an order.
        const twice = for (sorted[0..sorted.len -| 1], 1..) |s, i| {
            if (std.mem.eql(u8, s.symbol, sorted[i].symbol)) break true;
        } else false;
        const title = if (twice) "__.SYMDEF" else "__.SYMDEF SORTED";
        try out.appendSlice(gpa, title);
        try out.appendNTimes(gpa, 0, @intCast(index_name - title.len));
        try number(gpa, &out, u32, 8 * @as(u64, sorted.len), .little);
        var off: u64 = 0;
        for (sorted) |s| {
            try number(gpa, &out, u32, off, .little);
            try number(gpa, &out, u32, at[s.member], .little);
            off += s.symbol.len + 1;
        }
        try number(gpa, &out, u32, strings, .little);
        for (sorted) |s| {
            try out.appendSlice(gpa, s.symbol);
            try out.append(gpa, 0);
        }
        try out.appendNTimes(gpa, 0, @intCast(strings - names_len));
        for (members, at) |m, a| {
            std.debug.assert(out.items.len == a);
            const len = darwinName(a, m.name.len);
            const size = padded(m.data.len, 8);
            try header(gpa, &out, std.fmt.bufPrint(&buf, "#1/{d}", .{len}) catch return error.TooLarge, "100644", len + size);
            try out.appendSlice(gpa, m.name);
            try out.appendNTimes(gpa, 0, @intCast(len - m.name.len));
            try out.appendSlice(gpa, m.data);
            try out.appendNTimes(gpa, '\n', @intCast(size - m.data.len));
        }
        return out.toOwnedSlice(gpa);
    }

    // Names of more than 15 bytes, or with a blank at the end, go to a table of their own.
    const end: []const u8 = if (kind == .gnu) "/\n" else "\x00";
    var long: std.ArrayList(u8) = .empty;
    const long_at = try arena.alloc(?u64, members.len);
    for (members, long_at) |m, *l| {
        l.* = null;
        if (m.name.len <= 15) continue;
        l.* = long.items.len;
        try long.appendSlice(arena, m.name);
        try long.appendSlice(arena, end);
    }
    const n_sym: u64 = symbols.items.len;
    const first = 4 + 4 * n_sym + names_len;
    const second = 4 + 4 * @as(u64, members.len) + 4 + 2 * n_sym + names_len;
    var pos = magic.len + header_len + padded(first, 2);
    if (kind == .coff) pos += header_len + padded(second, 2);
    if (long.items.len > 0) pos += header_len + padded(long.items.len, 2);
    for (members, at) |m, *a| {
        a.* = pos;
        pos += header_len + padded(m.data.len, 2);
    }
    try header(gpa, &out, "/", "0", first);
    try number(gpa, &out, u32, n_sym, .big);
    for (symbols.items) |s| try number(gpa, &out, u32, at[s.member], .big);
    for (symbols.items) |s| {
        try out.appendSlice(gpa, s.symbol);
        try out.append(gpa, 0);
    }
    try pad(gpa, &out);
    if (kind == .coff) {
        const sorted = try arena.dupe(IndexEntry, symbols.items);
        std.mem.sort(IndexEntry, sorted, {}, bySymbol);
        try header(gpa, &out, "/", "0", second);
        try number(gpa, &out, u32, members.len, .little);
        for (at) |a| try number(gpa, &out, u32, a, .little);
        try number(gpa, &out, u32, n_sym, .little);
        for (sorted) |s| try number(gpa, &out, u16, @as(u64, s.member) + 1, .little);
        for (sorted) |s| {
            try out.appendSlice(gpa, s.symbol);
            try out.append(gpa, 0);
        }
        try pad(gpa, &out);
    }
    if (long.items.len > 0) {
        try header(gpa, &out, "//", "0", long.items.len);
        try out.appendSlice(gpa, long.items);
        try pad(gpa, &out);
    }
    for (members, at, long_at) |m, a, l| {
        std.debug.assert(out.items.len == a);
        var buf: [16]u8 = undefined;
        const name = if (l) |x| std.fmt.bufPrint(&buf, "/{d}", .{x}) catch return error.TooLarge else std.fmt.bufPrint(&buf, "{s}/", .{m.name}) catch unreachable;
        try header(gpa, &out, name, "100644", m.data.len);
        try out.appendSlice(gpa, m.data);
        try pad(gpa, &out);
    }
    return out.toOwnedSlice(gpa);
}

fn pad(gpa: std.mem.Allocator, out: *std.ArrayList(u8)) Error!void {
    if (out.items.len % 2 != 0) try out.append(gpa, '\n');
}

fn bySymbol(_: void, a: IndexEntry, b: IndexEntry) bool {
    return switch (std.mem.order(u8, a.symbol, b.symbol)) {
        .lt => true,
        .gt => false,
        .eq => a.member < b.member,
    };
}

// ---- reader ----

fn decimal(field: []const u8) Error!u64 {
    const digits = std.mem.trimEnd(u8, field, " ");
    if (digits.len == 0) return error.Malformed;
    var v: u64 = 0;
    for (digits) |c| {
        if (c < '0' or c > '9') return error.Malformed;
        v = std.math.add(u64, std.math.mul(u64, v, 10) catch return error.Malformed, c - '0') catch return error.Malformed;
    }
    return v;
}

/// Reads an archive of any of the three forms. Tables live in `arena`, names and contents point into
/// `bytes`. Every member and every entry of the index is checked.
pub fn read(arena: std.mem.Allocator, bytes: []const u8, limits: Limits) Error!Archive {
    if (std.mem.startsWith(u8, bytes, "!<thin>\n")) return error.Unsupported;
    if (!std.mem.startsWith(u8, bytes, magic)) return error.NotArchive;
    var members: std.ArrayList(Member) = .empty;
    var starts: std.AutoHashMapUnmanaged(u64, u32) = .empty;
    var index: ?[]const u8 = null;
    var wide = false;
    var second: ?[]const u8 = null;
    var long: ?[]const u8 = null;
    var kind: Kind = .gnu;
    var pos: usize = magic.len;
    while (pos < bytes.len) {
        const h = try part(bytes, pos, header_len);
        if (h[58] != '`' or h[59] != '\n') return error.Malformed;
        const body = try part(bytes, pos + header_len, try decimal(h[48..58]));
        const start = pos;
        pos += header_len + body.len;
        // Contents end at an even offset; the last member may lack the filler.
        if (pos % 2 != 0) {
            if (pos < bytes.len and bytes[pos] != '\n' and bytes[pos] != 0) return error.Malformed;
            pos += 1;
        }
        const field = std.mem.trimEnd(u8, h[0..16], " ");
        var name: []const u8 = field;
        var data = body;
        if (std.mem.eql(u8, field, "/") or std.mem.eql(u8, field, "/SYM64/")) {
            if (members.items.len != 0 or long != null) return error.Malformed;
            if (index == null) {
                index = body;
                wide = field.len > 1;
            } else {
                if (second != null or wide) return error.Malformed;
                second = body;
                kind = .coff;
            }
            continue;
        }
        if (std.mem.eql(u8, field, "//")) {
            if (long != null or members.items.len != 0) return error.Malformed;
            long = body;
            continue;
        }
        if (std.mem.startsWith(u8, field, "#1/")) {
            const len = try decimal(field[3..]);
            if (len > body.len) return error.Malformed;
            name = std.mem.trimEnd(u8, body[0..@intCast(len)], "\x00");
            data = body[@intCast(len)..];
            kind = .darwin;
        } else if (field.len > 1 and field[0] == '/') {
            const table = long orelse return error.Malformed;
            const at = try decimal(field[1..]);
            if (at >= table.len) return error.Malformed;
            // GNU ends a name with "/\n", Microsoft with a zero.
            const len = std.mem.indexOfAny(u8, table[@intCast(at)..], "\n\x00") orelse return error.Malformed;
            name = table[@intCast(at)..][0..len];
            if (table[@as(usize, @intCast(at)) + len] == '\n') {
                if (!std.mem.endsWith(u8, name, "/")) return error.Malformed;
                name = name[0 .. name.len - 1];
            }
        } else if (std.mem.endsWith(u8, field, "/")) name = field[0 .. field.len - 1];
        if (std.mem.startsWith(u8, name, "__.SYMDEF") and (name.len == 9 or std.mem.eql(u8, name[9..], " SORTED"))) {
            if (index != null or members.items.len != 0) return error.Malformed;
            index = data;
            kind = .darwin;
            continue;
        }
        if (name.len == 0 or std.mem.indexOfAny(u8, name, "\n\x00") != null) return error.Malformed;
        if (members.items.len >= limits.max_members) return error.TooLarge;
        try starts.put(arena, start, @intCast(members.items.len));
        try members.append(arena, .{ .name = name, .data = data });
    }
    return .{
        .kind = kind,
        .members = members.items,
        .index = if (index) |i| (if (kind == .darwin) try darwinIndex(arena, i, &starts, limits) else try gnuIndex(arena, i, wide, &starts, limits)) else &.{},
        .has_index = index != null,
    };
}

fn gnuIndex(arena: std.mem.Allocator, data: []const u8, wide: bool, starts: *const std.AutoHashMapUnmanaged(u64, u32), limits: Limits) Error![]IndexEntry {
    const width: usize = if (wide) 8 else 4;
    const big = struct {
        fn f(w: bool, b: []const u8, at: usize) u64 {
            return if (w) std.mem.readInt(u64, b[at..][0..8], .big) else std.mem.readInt(u32, b[at..][0..4], .big);
        }
    }.f;
    if (data.len < width) return error.Malformed;
    const n = big(wide, data, 0);
    if (n > limits.max_symbols) return error.TooLarge;
    const offsets = try part(data, width, n * width);
    var names = data[@intCast(width + n * width)..];
    const out = try arena.alloc(IndexEntry, @intCast(n));
    for (out, 0..) |*e, i| {
        const len = std.mem.indexOfScalar(u8, names, 0) orelse return error.Malformed;
        e.* = .{ .symbol = names[0..len], .member = starts.get(big(wide, offsets, i * width)) orelse return error.Malformed };
        if (len == 0) return error.Malformed;
        names = names[len + 1 ..];
    }
    return out;
}

fn darwinIndex(arena: std.mem.Allocator, data: []const u8, starts: *const std.AutoHashMapUnmanaged(u64, u32), limits: Limits) Error![]IndexEntry {
    if (data.len < 8) return error.Malformed;
    const size = int(u32, data, 0);
    if (size % 8 != 0) return error.Malformed;
    if (size / 8 > limits.max_symbols) return error.TooLarge;
    const table = try part(data, 4, size);
    const strings = try part(data, 8 + @as(u64, size), int(u32, try part(data, 4 + @as(u64, size), 4), 0));
    const out = try arena.alloc(IndexEntry, size / 8);
    for (out, 0..) |*e, i| {
        e.* = .{ .symbol = try string(strings, int(u32, table, i * 8)), .member = starts.get(int(u32, table, i * 8 + 4)) orelse return error.Malformed };
        if (e.symbol.len == 0) return error.Malformed;
    }
    return out;
}

const testing = std.testing;
const builtin = @import("builtin");
const image = @import("image.zig");
const target_mod = @import("../target/target.zig");

fn sampleObject(alloc: std.mem.Allocator, target: target_mod.Target, defines: []const []const u8, needs: []const u8) ![]u8 {
    var img = image.EncodedImage.init(alloc, target);
    defer img.deinit();
    const text = try img.addSection(.text, switch (target.os) {
        .macos => "__text",
        else => ".text",
    }, 4);
    for (defines, 0..) |d, i| {
        try img.sections.items[text].bytes.appendSlice(alloc, if (target.arch == .aarch64) &.{ 0xc0, 0x03, 0x5f, 0xd6 } else &.{ 0xc3, 0x90, 0x90, 0x90 });
        _ = try img.addSymbol(.{ .name = d, .binding = .global, .section_index = text, .offset = 4 * i, .size = 4 });
    }
    _ = try img.addSymbol(.{ .name = needs, .binding = .extern_undef });
    return switch (target.os) {
        .macos => @import("macho.zig").writeObject(alloc, &img),
        .linux => @import("elf.zig").writeObject(alloc, &img),
        .windows => @import("coff.zig").writeObject(alloc, &img),
    };
}

const Sample = struct { kind: Kind, target: target_mod.Target, lead: []const u8 };
const samples = [_]Sample{
    .{ .kind = .gnu, .target = .x86_64_linux, .lead = "" },
    .{ .kind = .darwin, .target = .aarch64_macos, .lead = "_" },
    .{ .kind = .coff, .target = .x86_64_windows, .lead = "" },
};

test "L01 archives of the three forms: members, long names and index come back, equal input gives equal bytes" {
    const alloc = testing.allocator;
    for (samples) |c| {
        const a = try sampleObject(alloc, c.target, &.{ "one", "a_much_longer_symbol_name" }, "two");
        defer alloc.free(a);
        const b = try sampleObject(alloc, c.target, &.{"two"}, "one");
        defer alloc.free(b);
        const members = [_]Member{
            .{ .name = "b.o", .data = b },
            .{ .name = "a_member_with_a_long_name.o", .data = a },
            .{ .name = "fifteen_bytes.o", .data = "no object" },
        };
        const bytes = try write(alloc, c.kind, &members);
        defer alloc.free(bytes);
        const again = try write(alloc, c.kind, &members);
        defer alloc.free(again);
        try testing.expectEqualSlices(u8, bytes, again);
        var arena = std.heap.ArenaAllocator.init(alloc);
        defer arena.deinit();
        const r = try read(arena.allocator(), bytes, .{});
        try testing.expectEqual(c.kind, r.kind);
        try testing.expectEqual(members.len, r.members.len);
        for (members, r.members) |m, got| {
            try testing.expectEqualStrings(m.name, got.name);
            // Apple's form counts the filler behind the contents as contents.
            try testing.expectEqualSlices(u8, m.data, got.data[0..m.data.len]);
            try testing.expect(got.data.len == m.data.len or (c.kind == .darwin and got.data.len == padded(m.data.len, 8)));
            if (c.kind == .darwin) try testing.expectEqual(0, (@intFromPtr(got.data.ptr) - @intFromPtr(bytes.ptr)) % 8);
        }
        try testing.expectEqual(3, r.index.len);
        for ([_]struct { []const u8, u32 }{ .{ "one", 1 }, .{ "a_much_longer_symbol_name", 1 }, .{ "two", 0 } }) |want| {
            const found = for (r.index) |e| {
                if (std.mem.startsWith(u8, e.symbol, c.lead) and std.mem.eql(u8, e.symbol[c.lead.len..], want[0])) break e.member;
            } else null;
            try testing.expectEqual(want[1], found);
        }
        const empty = try write(alloc, c.kind, &.{});
        defer alloc.free(empty);
        const none = try read(arena.allocator(), empty, .{});
        try testing.expect(none.members.len == 0 and none.index.len == 0 and none.has_index);
        try testing.expectError(error.TooLarge, read(arena.allocator(), bytes, .{ .max_members = 2 }));
        try testing.expectError(error.TooLarge, read(arena.allocator(), bytes, .{ .max_symbols = 2 }));
    }
    for ([_][]const u8{ "", "dir/a.o", "a\nb", "a\x00b" }) |name| {
        try testing.expectError(error.InvalidMember, write(alloc, .gnu, &.{.{ .name = name, .data = "" }}));
    }
    try testing.expectError(error.InvalidMember, write(alloc, .gnu, &.{.{ .name = "a.o", .data = "\x7fELF broken" }}));
}

test "L01 damaged archives are rejected or read, never trusted" {
    const alloc = testing.allocator;
    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    for (samples) |c| {
        const a = try sampleObject(alloc, c.target, &.{"one"}, "two");
        defer alloc.free(a);
        const bytes = try write(alloc, c.kind, &.{ .{ .name = "a_member_with_a_long_name.o", .data = a }, .{ .name = "b.o", .data = "xy" } });
        defer alloc.free(bytes);
        const bad = try alloc.dupe(u8, bytes);
        defer alloc.free(bad);
        for (0..bytes.len) |n| {
            _ = arena.reset(.retain_capacity);
            const r = read(arena.allocator(), bytes[0..n], .{}) catch continue;
            // A cut between two members leaves an archive whose index names a lost member, or no index.
            try testing.expect(r.index.len == 0 or r.members.len >= 1);
        }
        for (0..bytes.len) |i| for ([_]u8{ 0xff, '9', '/', ' ', 0, bytes[i] ^ 1 }) |v| {
            _ = arena.reset(.retain_capacity);
            bad[i] = v;
            defer bad[i] = bytes[i];
            const r = read(arena.allocator(), bad, .{}) catch continue;
            for (r.members) |m| {
                const at = @intFromPtr(m.data.ptr) - @intFromPtr(bad.ptr);
                try testing.expect(at + m.data.len <= bad.len);
                _ = definedSymbols(arena.allocator(), m.data) catch |e| try testing.expect(e == error.InvalidMember);
            }
            for (r.index) |e| try testing.expect(e.member < r.members.len);
        };
    }
    const h = "a.o/            0           0     0     100644  ";
    const Case = struct { text: []const u8, e: Error };
    for ([_]Case{
        .{ .text = "", .e = error.NotArchive },
        .{ .text = "!<arch>", .e = error.NotArchive },
        .{ .text = "!<thin>\n", .e = error.Unsupported },
        .{ .text = magic ++ "short", .e = error.Malformed },
        .{ .text = magic ++ h ++ "4         `\nabc", .e = error.Malformed }, // one byte missing
        .{ .text = magic ++ h ++ "4         xxabcd", .e = error.Malformed }, // no end mark
        .{ .text = magic ++ h ++ "-4        `\nabcd", .e = error.Malformed },
        .{ .text = magic ++ h ++ "          `\nabcd", .e = error.Malformed },
        .{ .text = magic ++ h ++ "3         `\nabcX" ++ h ++ "0         `\n", .e = error.Malformed }, // wrong filler
        .{ .text = magic ++ "/7" ++ h[4..] ++ "  " ++ "4         `\nabcd", .e = error.Malformed }, // no table of long names
        .{ .text = magic ++ "#1/9            " ++ h[16..] ++ "4         `\nabcd", .e = error.Malformed },
        .{ .text = magic ++ h ++ "0         `\n" ++ "/               " ++ h[16..] ++ "4         `\n\x00\x00\x00\x00", .e = error.Malformed }, // index behind a member
        .{ .text = magic ++ "/               " ++ h[16..] ++ "4         `\n\x00\x00\x00\x01", .e = error.Malformed }, // one symbol, no offset
        .{ .text = magic ++ "/               " ++ h[16..] ++ "4         `\n\xff\xff\xff\xff", .e = error.TooLarge },
        .{ .text = magic ++ "/               " ++ h[16..] ++ "10        `\n\x00\x00\x00\x01\x00\x00\x00\x08f\x00", .e = error.Malformed }, // no member there
    }) |c| {
        _ = arena.reset(.retain_capacity);
        try testing.expectError(c.e, read(arena.allocator(), c.text, .{}));
    }
}

test "L01 the platform tools read our archives and the reader reads theirs" {
    if (builtin.os.tag != .macos) return;
    const alloc = testing.allocator;
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const a = try sampleObject(alloc, .aarch64_macos, &.{ "one", "three" }, "two");
    defer alloc.free(a);
    const b = try sampleObject(alloc, .aarch64_macos, &.{"two"}, "one");
    defer alloc.free(b);
    const ours = try write(alloc, .darwin, &.{ .{ .name = "first_of_two_members.o", .data = a }, .{ .name = "b.o", .data = b } });
    defer alloc.free(ours);
    try tmp.dir.writeFile(io, .{ .sub_path = "ours.a", .data = ours });
    try tmp.dir.writeFile(io, .{ .sub_path = "first_of_two_members.o", .data = a });
    try tmp.dir.writeFile(io, .{ .sub_path = "b.o", .data = b });
    try tmp.dir.writeFile(io, .{ .sub_path = "main.c", .data = "extern void one(void), two(void), three(void); int main(void) { one(); two(); three(); return 7; }" });
    const Step = struct { argv: []const []const u8, code: u8, says: []const u8 = "" };
    for ([_]Step{
        .{ .argv = &.{ "/usr/bin/ar", "-t", "ours.a" }, .code = 0, .says = "first_of_two_members.o\nb.o\n" },
        .{ .argv = &.{ "/usr/bin/nm", "-g", "ours.a" }, .code = 0, .says = " T _three\n" },
        .{ .argv = &.{ "/usr/bin/cc", "main.c", "ours.a", "-o", "main" }, .code = 0 },
        .{ .argv = &.{"./main"}, .code = 7 },
        .{ .argv = &.{ "/usr/bin/ar", "-rcs", "theirs.a", "first_of_two_members.o", "b.o" }, .code = 0 },
    }) |s| {
        const r = try std.process.run(alloc, io, .{ .argv = s.argv, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(r.stdout);
        defer alloc.free(r.stderr);
        errdefer std.debug.print("{s}: {s}{s}\n", .{ s.argv[0], r.stdout, r.stderr });
        try testing.expectEqual(std.process.Child.Term{ .exited = s.code }, r.term);
        try testing.expect(std.mem.indexOf(u8, r.stdout, s.says) != null);
    }
    const theirs = try tmp.dir.readFileAlloc(io, "theirs.a", alloc, .limited(1 << 20));
    defer alloc.free(theirs);
    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const r = try read(arena.allocator(), theirs, .{});
    try testing.expectEqual(.darwin, r.kind);
    try testing.expectEqual(2, r.members.len);
    try testing.expectEqualStrings("first_of_two_members.o", r.members[0].name);
    try testing.expectEqualSlices(u8, b, r.members[1].data[0..b.len]);
    try testing.expectEqual(3, r.index.len);
}
