//! L01/L02: reads little-endian ELF64 relocatable objects.
//!
//! The input is not trusted: every size, index, offset and string is checked before use, and an
//! object that breaks a rule is rejected as a whole. Names and section contents point into the input.
const std = @import("std");

pub const Error = error{ NotElf, Unsupported, Malformed, OutOfMemory };

pub const SHT_PROGBITS = 1;
pub const SHT_SYMTAB = 2;
pub const SHT_STRTAB = 3;
pub const SHT_RELA = 4;
pub const SHT_NOBITS = 8;
pub const SHT_REL = 9;
pub const SHT_INIT_ARRAY = 14;
pub const SHT_FINI_ARRAY = 15;
pub const SHT_PREINIT_ARRAY = 16;
pub const SHT_GROUP = 17;
pub const SHF_WRITE = 1;
pub const SHF_ALLOC = 2;
pub const SHF_EXECINSTR = 4;
pub const SHF_TLS = 0x400;

pub const Section = struct {
    name: []const u8,
    kind: u32,
    flags: u64,
    /// Empty for `SHT_NOBITS`.
    data: []const u8,
    size: u64,
    alignment: u64,
    relocs: []const Reloc = &.{},
};

pub const Place = union(enum) {
    undefined,
    absolute,
    common,
    section: u32,
};

pub const Binding = enum { local, global, weak };

pub const Symbol = struct {
    name: []const u8,
    binding: Binding,
    /// `STT_*`.
    kind: u4,
    place: Place,
    value: u64,
    size: u64,
};

pub const Reloc = struct {
    offset: u64,
    kind: u32,
    symbol: u32,
    addend: i64,
};

/// Tables live in the allocator given to `parse`; an arena is expected.
pub const Object = struct {
    machine: u16,
    sections: []Section,
    symbols: []Symbol,
};

pub fn isElf(bytes: []const u8) bool {
    return bytes.len >= 4 and std.mem.eql(u8, bytes[0..4], "\x7fELF");
}

fn int(comptime T: type, bytes: []const u8, at: usize) T {
    return std.mem.readInt(T, bytes[at..][0..@sizeOf(T)], .little);
}

/// `bytes[start..][0..len]`, checked.
fn slice(bytes: []const u8, start: u64, len: u64) Error![]const u8 {
    const end = std.math.add(u64, start, len) catch return error.Malformed;
    if (end > bytes.len) return error.Malformed;
    return bytes[@intCast(start)..@intCast(end)];
}

/// The NUL-terminated string at `at` of a string table.
fn string(table: []const u8, at: u32) Error![]const u8 {
    if (at >= table.len) return error.Malformed;
    const end = std.mem.indexOfScalarPos(u8, table, at, 0) orelse return error.Malformed;
    return table[at..end];
}

const Header = struct { name: u32, kind: u32, flags: u64, offset: u64, size: u64, link: u32, info: u32, alignment: u64, entsize: u64 };

pub fn parse(arena: std.mem.Allocator, bytes: []const u8) Error!Object {
    if (!isElf(bytes)) return error.NotElf;
    if (bytes.len < 64) return error.Malformed;
    // ELFCLASS64, ELFDATA2LSB; `ET_REL`.
    if (bytes[4] != 2 or bytes[5] != 1) return error.Unsupported;
    if (bytes[6] != 1 or int(u32, bytes, 20) != 1) return error.Malformed;
    if (int(u16, bytes, 16) != 1) return error.Unsupported;
    if (int(u16, bytes, 52) != 64) return error.Malformed;
    const shoff = int(u64, bytes, 40);
    const shnum: u32 = int(u16, bytes, 60);
    const shstrndx = int(u16, bytes, 62);
    if (shnum == 0) {
        // Either no sections or more than 65279 of them, counted elsewhere.
        if (shoff != 0) return error.Unsupported;
        return .{ .machine = int(u16, bytes, 18), .sections = &.{}, .symbols = &.{} };
    }
    if (int(u16, bytes, 58) != 64) return error.Malformed;
    if (shstrndx >= shnum) return error.Malformed;
    const table = try slice(bytes, shoff, @as(u64, shnum) * 64);
    const heads = try arena.alloc(Header, shnum);
    for (heads, 0..) |*h, i| {
        const e = table[i * 64 ..][0..64];
        h.* = .{
            .name = int(u32, e, 0),
            .kind = int(u32, e, 4),
            .flags = int(u64, e, 8),
            .offset = int(u64, e, 24),
            .size = int(u64, e, 32),
            .link = int(u32, e, 40),
            .info = int(u32, e, 44),
            .alignment = @max(1, int(u64, e, 48)),
            .entsize = int(u64, e, 56),
        };
        if (!std.math.isPowerOfTwo(h.alignment)) return error.Malformed;
    }
    if (heads[0].kind != 0) return error.Malformed;
    if (heads[shstrndx].kind != SHT_STRTAB) return error.Malformed;
    const names = try slice(bytes, heads[shstrndx].offset, heads[shstrndx].size);
    const sections = try arena.alloc(Section, shnum);
    var symtab: ?u32 = null;
    for (heads, sections, 0..) |h, *s, i| {
        if (i == 0) {
            s.* = .{ .name = "", .kind = 0, .flags = 0, .data = "", .size = 0, .alignment = 1 };
            continue;
        }
        s.* = .{
            .name = try string(names, h.name),
            .kind = h.kind,
            .flags = h.flags,
            .data = if (h.kind == SHT_NOBITS or h.kind == 0) "" else try slice(bytes, h.offset, h.size),
            .size = h.size,
            .alignment = h.alignment,
        };
        if (h.kind == SHT_SYMTAB) {
            if (symtab != null) return error.Malformed;
            symtab = @intCast(i);
        }
    }
    try checkOverlap(arena, heads);
    const symbols = if (symtab) |t| try readSymbols(arena, heads, sections, t) else @as([]Symbol, &.{});
    for (heads) |h| {
        if (h.kind == SHT_REL) return error.Unsupported;
        if (h.kind != SHT_RELA) continue;
        if (h.entsize != 24 or h.size % 24 != 0) return error.Malformed;
        if (h.info == 0 or h.info >= shnum or symtab == null or h.link != symtab.?) return error.Malformed;
        const data = try slice(bytes, h.offset, h.size);
        const list = try arena.alloc(Reloc, data.len / 24);
        for (list, 0..) |*r, k| {
            const e = data[k * 24 ..][0..24];
            const info = int(u64, e, 8);
            r.* = .{ .offset = int(u64, e, 0), .kind = @truncate(info), .symbol = @intCast(info >> 32), .addend = int(i64, e, 16) };
            if (r.symbol >= symbols.len or r.offset >= sections[h.info].data.len) return error.Malformed;
        }
        if (sections[h.info].relocs.len != 0 and list.len != 0) return error.Malformed;
        if (list.len != 0) sections[h.info].relocs = list;
    }
    return .{ .machine = int(u16, bytes, 18), .sections = sections, .symbols = symbols };
}

/// No byte of the file belongs to two sections.
fn checkOverlap(arena: std.mem.Allocator, heads: []const Header) Error!void {
    const Range = struct { start: u64, end: u64 };
    var ranges: std.ArrayList(Range) = .empty;
    for (heads) |h| {
        if (h.kind == 0 or h.kind == SHT_NOBITS or h.size == 0) continue;
        if (h.offset < 64) return error.Malformed;
        try ranges.append(arena, .{ .start = h.offset, .end = h.offset + h.size });
    }
    std.mem.sort(Range, ranges.items, {}, struct {
        fn less(_: void, a: Range, b: Range) bool {
            return a.start < b.start;
        }
    }.less);
    for (ranges.items[0..ranges.items.len -| 1], ranges.items[@min(1, ranges.items.len)..]) |a, b| {
        if (a.end > b.start) return error.Malformed;
    }
}

fn readSymbols(arena: std.mem.Allocator, heads: []const Header, sections: []const Section, t: u32) Error![]Symbol {
    const h = heads[t];
    const data = sections[t].data;
    if (h.entsize != 24 or data.len % 24 != 0 or data.len == 0) return error.Malformed;
    if (h.link >= heads.len or heads[h.link].kind != SHT_STRTAB) return error.Malformed;
    const strings = sections[h.link].data;
    const symbols = try arena.alloc(Symbol, data.len / 24);
    if (h.info > symbols.len) return error.Malformed;
    for (symbols, 0..) |*s, i| {
        const e = data[i * 24 ..][0..24];
        const name = int(u32, e, 0);
        const shndx = int(u16, e, 6);
        const kind: u4 = @truncate(e[4]);
        s.* = .{
            .name = if (name == 0) "" else try string(strings, name),
            .binding = switch (e[4] >> 4) {
                0 => .local,
                1 => .global,
                2 => .weak,
                else => return error.Unsupported,
            },
            .kind = kind,
            .place = switch (shndx) {
                0 => .undefined,
                0xfff1 => .absolute,
                0xfff2 => .common,
                else => place: {
                    // `SHN_XINDEX` and the other reserved numbers.
                    if (shndx >= 0xff00) return error.Unsupported;
                    if (shndx >= heads.len) return error.Malformed;
                    break :place .{ .section = shndx };
                },
            },
            .value = int(u64, e, 8),
            .size = int(u64, e, 16),
        };
        // Local symbols come first; `sh_info` is the first other one.
        if ((s.binding == .local) != (i < h.info)) return error.Malformed;
        if (s.binding != .local and s.name.len == 0) return error.Malformed;
        if (s.place == .section and s.value > sections[s.place.section].size) return error.Malformed;
    }
    return symbols;
}

const testing = std.testing;
const image = @import("image.zig");
const elf = @import("elf.zig");
const target_mod = @import("../target/target.zig");

fn sample(alloc: std.mem.Allocator) ![]u8 {
    var img = image.EncodedImage.init(alloc, target_mod.Target.x86_64_linux);
    defer img.deinit();
    const text = try img.addSection(.text, ".text", 16);
    const bss = try img.addSection(.bss, ".bss", 8);
    try img.sections.items[text].bytes.appendSlice(alloc, &.{ 0xe8, 0, 0, 0, 0, 0xc3 });
    img.sections.items[bss].zero_fill_size = 32;
    const ext = try img.addSymbol(.{ .name = "other", .binding = .extern_undef });
    _ = try img.addSymbol(.{ .name = "f", .binding = .global, .section_index = text, .offset = 0, .size = 6 });
    _ = try img.addSymbol(.{ .name = "room", .binding = .local, .section_index = bss, .offset = 8, .size = 8 });
    try img.fixups.append(alloc, .{ .section_index = text, .offset = 1, .kind = .x86_64_plt32, .target_symbol = ext, .addend = -4 });
    return elf.writeObject(alloc, &img);
}

test "L01 the ELF64 reader returns what the writer wrote" {
    const obj = try sample(testing.allocator);
    defer testing.allocator.free(obj);
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const o = try parse(arena.allocator(), obj);
    try testing.expectEqual(62, o.machine);
    var seen: u32 = 0;
    for (o.symbols) |s| {
        if (std.mem.eql(u8, s.name, "f")) {
            seen += 1;
            try testing.expect(s.binding == .global and s.value == 0 and s.size == 6);
            const sec = o.sections[s.place.section];
            try testing.expectEqualStrings(".text", sec.name);
            try testing.expectEqualSlices(u8, &.{ 0xe8, 0, 0, 0, 0, 0xc3 }, sec.data);
            try testing.expectEqual(1, sec.relocs.len);
            try testing.expectEqual(Reloc{ .offset = 1, .kind = 4, .symbol = sec.relocs[0].symbol, .addend = -4 }, sec.relocs[0]);
            try testing.expectEqualStrings("other", o.symbols[sec.relocs[0].symbol].name);
        } else if (std.mem.eql(u8, s.name, "room")) {
            seen += 1;
            const sec = o.sections[s.place.section];
            try testing.expect(s.binding == .local and s.value == 8 and sec.kind == SHT_NOBITS and sec.size == 32 and sec.data.len == 0);
        } else if (std.mem.eql(u8, s.name, "other")) {
            seen += 1;
            try testing.expect(s.place == .undefined);
        }
    }
    try testing.expectEqual(3, seen);
}

test "L01 damaged ELF64 objects are rejected or read, never trusted" {
    const obj = try sample(testing.allocator);
    defer testing.allocator.free(obj);
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const bad = try testing.allocator.dupe(u8, obj);
    defer testing.allocator.free(bad);
    // Every shorter prefix loses the section headers, which are last or refer behind the end.
    for (0..obj.len) |n| {
        _ = arena.reset(.retain_capacity);
        try testing.expect(std.meta.isError(parse(arena.allocator(), obj[0..n])));
    }
    // Every byte set to values that make sizes, indexes and offsets large.
    for (0..obj.len) |i| for ([_]u8{ 0xff, 0x7f, 0x01, obj[i] ^ 0x10 }) |v| {
        _ = arena.reset(.retain_capacity);
        bad[i] = v;
        if (parse(arena.allocator(), bad)) |o| {
            for (o.sections) |s| for (s.relocs) |r| {
                try testing.expect(r.symbol < o.symbols.len and r.offset < s.data.len);
            };
        } else |_| {}
        bad[i] = obj[i];
    };
    const Edit = struct { at: usize, v: u8, e: Error };
    const shoff: usize = @intCast(int(u64, obj, 40));
    const n = int(u16, obj, 60);
    const symtab = for (0..n) |i| {
        if (int(u32, obj, shoff + i * 64 + 4) == SHT_SYMTAB) break shoff + i * 64;
    } else unreachable;
    const text = for (0..n) |i| {
        if (int(u64, obj, shoff + i * 64 + 8) == SHF_ALLOC | SHF_EXECINSTR) break shoff + i * 64;
    } else unreachable;
    for ([_]Edit{
        .{ .at = 4, .v = 1, .e = error.Unsupported }, // 32 bits
        .{ .at = 5, .v = 2, .e = error.Unsupported }, // big endian
        .{ .at = 16, .v = 2, .e = error.Unsupported }, // an executable
        .{ .at = 62, .v = @intCast(n), .e = error.Malformed }, // no such string table
        .{ .at = symtab + 44, .v = 0, .e = error.Malformed }, // locals behind the first global
        .{ .at = symtab + 56, .v = 16, .e = error.Malformed }, // entry size
        .{ .at = symtab + 48, .v = 3, .e = error.Malformed }, // alignment
        .{ .at = symtab + 24, .v = 0x40, .e = error.Malformed }, // overlaps the code
        .{ .at = text + 32, .v = 0x80, .e = error.Malformed }, // code as long as the next sections
    }) |c| {
        _ = arena.reset(.retain_capacity);
        bad[c.at] = c.v;
        try testing.expectError(c.e, parse(arena.allocator(), bad));
        bad[c.at] = obj[c.at];
    }
}
