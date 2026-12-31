//! L02: links x86-64 ELF64 objects and archives into a static Linux executable, without a platform
//! linker.
//!
//! Scope: position-dependent static images with an explicit entry symbol. The result needs no loader
//! and gets no startup code: the entry runs as the kernel starts it. What is not handled is refused
//! with its name, never skipped: thread-local storage, section groups (COMDAT), common symbols,
//! indirect functions, constructor tables, dynamic linking.
//!
//! Three loadable segments (read, read+execute, read+write) and a stack that is not executable. The
//! output depends on the inputs and their order alone.
const std = @import("std");
const elf_read = @import("../object/elf_read.zig");
const archive = @import("../object/archive.zig");

pub const Input = struct {
    /// Shown in messages.
    name: []const u8,
    /// A relocatable object or an archive of them.
    bytes: []const u8,
};

pub const Options = struct {
    entry: []const u8 = "_start",
    base: u64 = 0x40_0000,
    /// Size of the output and of zero-filled storage together.
    max_image: u64 = 1 << 30,
};

pub const Error = error{
    MissingInputs,
    InvalidInput,
    Unsupported,
    UndefinedSymbol,
    DuplicateSymbol,
    RelocationOverflow,
    TooLarge,
    OutOfMemory,
};

/// Why a link failed, in one line.
pub const Diagnostic = struct {
    buf: [512]u8 = undefined,
    len: usize = 0,

    pub fn text(self: *const Diagnostic) []const u8 {
        return self.buf[0..self.len];
    }

    fn set(self: *Diagnostic, comptime fmt: []const u8, args: anytype) void {
        var w: std.Io.Writer = .fixed(&self.buf);
        w.print(fmt, args) catch {}; // a longer message is cut
        self.len = w.end;
    }
};

const page = 0x1000;

const Class = enum { rodata, text, data, bss };

const File = struct {
    name: []const u8,
    /// The archive member, or empty.
    member: []const u8,
    object: elf_read.Object,
    /// Address of every section, 0 where it is not loaded.
    address: []u64,
};

const Place = struct { file: u32, symbol: u32 };

const Linker = struct {
    arena: std.mem.Allocator,
    diag: *Diagnostic,
    opts: Options,
    files: std.ArrayList(File) = .empty,
    /// Every non-local name that some file defines.
    defined: std.StringArrayHashMapUnmanaged(Place) = .empty,
    /// Names somebody needs, with the first file that does; removed when they are defined.
    wanted: std.StringArrayHashMapUnmanaged(u32) = .empty,
    /// First and last address of the stack maps (`codegen/stack_map.zig`), which lie next to each other.
    stack_maps: [2]u64 = .{ 0, 0 },

    fn fail(self: *Linker, e: Error, comptime fmt: []const u8, args: anytype) Error {
        self.diag.set(fmt, args);
        return e;
    }

    fn title(self: *Linker, i: usize) []const u8 {
        const f = self.files.items[i];
        if (f.member.len == 0) return f.name;
        return std.fmt.allocPrint(self.arena, "{s}({s})", .{ f.name, f.member }) catch f.name;
    }

    fn addObject(self: *Linker, name: []const u8, member: []const u8, bytes: []const u8) Error!void {
        const object = elf_read.parse(self.arena, bytes) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            error.NotElf => return self.fail(error.InvalidInput, "{s}: '{s}' is no ELF object", .{ name, member }),
            error.Unsupported => return self.fail(error.Unsupported, "{s}: '{s}' is no ELF64 object this linker reads", .{ name, member }),
            error.Malformed => return self.fail(error.InvalidInput, "{s}: '{s}' is damaged", .{ name, member }),
        };
        const i: u32 = @intCast(self.files.items.len);
        const address = try self.arena.alloc(u64, object.sections.len);
        @memset(address, 0);
        try self.files.append(self.arena, .{ .name = name, .member = member, .object = object, .address = address });
        if (object.machine != 62) return self.fail(error.Unsupported, "{s}: not an x86-64 object", .{self.title(i)});
        for (object.sections) |s| {
            if (s.kind == elf_read.SHT_GROUP) return self.fail(error.Unsupported, "{s}: section groups (COMDAT) are not supported", .{self.title(i)});
            if (s.flags & elf_read.SHF_ALLOC == 0 or s.size == 0) continue;
            if (s.flags & elf_read.SHF_TLS != 0) return self.fail(error.Unsupported, "{s}: {s}: thread-local storage is not supported", .{ self.title(i), s.name });
            switch (s.kind) {
                elf_read.SHT_INIT_ARRAY, elf_read.SHT_FINI_ARRAY, elf_read.SHT_PREINIT_ARRAY => return self.fail(error.Unsupported, "{s}: {s}: nothing would run the constructor table", .{ self.title(i), s.name }),
                else => {},
            }
            if (s.flags & elf_read.SHF_WRITE != 0 and s.flags & elf_read.SHF_EXECINSTR != 0) return self.fail(error.Unsupported, "{s}: {s}: writable and executable", .{ self.title(i), s.name });
            if (s.alignment > page) return self.fail(error.Unsupported, "{s}: {s}: aligned to more than a page", .{ self.title(i), s.name });
        }
        for (object.symbols, 0..) |s, k| {
            if (s.kind == 6 or s.kind == 10) return self.fail(error.Unsupported, "{s}: symbol '{s}': thread-local and indirect symbols are not supported", .{ self.title(i), s.name });
            if (s.binding == .local) continue;
            if (s.place == .common) return self.fail(error.Unsupported, "{s}: common symbol '{s}' is not supported (compile with -fno-common)", .{ self.title(i), s.name });
            if (s.place == .undefined) {
                if (s.binding == .global and !self.defined.contains(s.name)) {
                    const w = try self.wanted.getOrPut(self.arena, s.name);
                    if (!w.found_existing) w.value_ptr.* = i;
                }
                continue;
            }
            const slot = try self.defined.getOrPut(self.arena, s.name);
            if (slot.found_existing) {
                const old = slot.value_ptr.*;
                const old_weak = self.files.items[old.file].object.symbols[old.symbol].binding == .weak;
                if (s.binding == .weak) continue; // the first one stays
                if (!old_weak) return self.fail(error.DuplicateSymbol, "symbol '{s}' is defined in {s} and in {s}", .{ s.name, self.title(old.file), self.title(i) });
            }
            slot.value_ptr.* = .{ .file = i, .symbol = @intCast(k) };
            _ = self.wanted.swapRemove(s.name);
        }
    }
};

/// Links `inputs` and returns the executable. On failure `diag` says why.
pub fn link(gpa: std.mem.Allocator, inputs: []const Input, opts: Options, diag: *Diagnostic) Error![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var l: Linker = .{ .arena = arena, .diag = diag, .opts = opts };
    if (inputs.len == 0) return l.fail(error.MissingInputs, "nothing to link", .{});
    if (opts.base % page != 0 or opts.base < page or opts.base > 1 << 46) return l.fail(error.InvalidInput, "the base address must be a multiple of {d}", .{page});

    // Objects first, then the members of the archives that define what is still missing, until no
    // archive has any of it. The order of archives on the command line does not matter for what is
    // found, only for which of two definitions is taken.
    const Library = struct { name: []const u8, content: archive.Archive, index: []const archive.IndexEntry, taken: []bool };
    var libraries: std.ArrayList(Library) = .empty;
    for (inputs) |in| {
        if (elf_read.isElf(in.bytes)) {
            try l.addObject(in.name, "", in.bytes);
            continue;
        }
        const a = archive.read(arena, in.bytes, .{}) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            error.NotArchive => return l.fail(error.InvalidInput, "{s}: neither an ELF object nor an archive", .{in.name}),
            error.Unsupported => return l.fail(error.Unsupported, "{s}: thin archives are not supported", .{in.name}),
            else => return l.fail(error.InvalidInput, "{s}: damaged archive", .{in.name}),
        };
        var index = a.index;
        if (!a.has_index) {
            // Without an index the members say themselves what they define.
            var own: std.ArrayList(archive.IndexEntry) = .empty;
            for (a.members, 0..) |m, i| {
                const names = archive.definedSymbols(arena, m.data) catch |e| return if (e == error.OutOfMemory) error.OutOfMemory else l.fail(error.InvalidInput, "{s}: '{s}' is damaged", .{ in.name, m.name });
                for (names) |n| try own.append(arena, .{ .symbol = n, .member = @intCast(i) });
            }
            index = own.items;
        }
        const taken = try arena.alloc(bool, a.members.len);
        @memset(taken, false);
        try libraries.append(arena, .{ .name = in.name, .content = a, .index = index, .taken = taken });
    }
    if (!l.defined.contains(opts.entry)) {
        const w = try l.wanted.getOrPut(arena, opts.entry);
        if (!w.found_existing) w.value_ptr.* = std.math.maxInt(u32);
    }
    var again = true;
    while (again) {
        again = false;
        for (libraries.items) |lib| for (lib.index) |e| {
            if (lib.taken[e.member] or !l.wanted.contains(e.symbol)) continue;
            lib.taken[e.member] = true;
            again = true;
            const m = lib.content.members[e.member];
            try l.addObject(lib.name, m.name, m.data);
            if (l.wanted.contains(e.symbol)) return l.fail(error.InvalidInput, "{s}: the index promises '{s}' in '{s}', which does not define it", .{ lib.name, e.symbol, m.name });
        };
    }
    for (l.files.items) |f| for (f.object.sections) |s| if (std.mem.eql(u8, s.name, stack_map_section)) {
        for (stack_map_marks) |n| _ = l.wanted.swapRemove(n);
    };
    if (l.wanted.count() > 0) {
        const by = l.wanted.values()[0];
        if (by == std.math.maxInt(u32)) return l.fail(error.UndefinedSymbol, "the entry symbol '{s}' is not defined", .{l.wanted.keys()[0]});
        return l.fail(error.UndefinedSymbol, "symbol '{s}' is not defined, needed by {s} ({d} undefined in all)", .{ l.wanted.keys()[0], l.title(by), l.wanted.count() });
    }
    const at = l.defined.get(opts.entry).?;
    const file = l.files.items[at.file].object;
    const place = file.symbols[at.symbol].place;
    if (place != .section or classOf(file.sections[place.section]) != .text) return l.fail(error.InvalidInput, "the entry symbol '{s}' is not in code", .{opts.entry});
    return layout(gpa, &l);
}

const stack_map_section = "hadron_gcmap";
/// What other linkers define around a section of that name, and `hadron_gcmap.h` asks for.
const stack_map_marks = [2][]const u8{ "__start_" ++ stack_map_section, "__stop_" ++ stack_map_section };

const Piece = struct { file: u32, section: u32 };

const Output = struct {
    name: []const u8,
    pieces: std.ArrayList(Piece) = .empty,
    address: u64 = 0,
    offset: u64 = 0,
    size: u64 = 0,
    alignment: u64 = 1,
};

fn classOf(s: elf_read.Section) ?Class {
    if (s.flags & elf_read.SHF_ALLOC == 0) return null;
    // Nothing in a program without a C library or section headers could find it.
    if (std.mem.eql(u8, s.name, ".eh_frame")) return null;
    if (s.flags & elf_read.SHF_EXECINSTR != 0) return .text;
    if (s.flags & elf_read.SHF_WRITE == 0) return .rodata;
    return if (s.kind == elf_read.SHT_NOBITS) .bss else .data;
}

fn layout(gpa: std.mem.Allocator, l: *Linker) Error![]u8 {
    const arena = l.arena;
    var outs = [_]Output{ .{ .name = ".rodata" }, .{ .name = ".text" }, .{ .name = ".data" }, .{ .name = ".bss" } };
    for ([_]bool{ false, true }) |maps| for (l.files.items, 0..) |f, fi| for (f.object.sections, 0..) |s, si| {
        const class = classOf(s) orelse continue;
        if (std.mem.eql(u8, s.name, stack_map_section) != maps) continue;
        if (class == .text and s.kind == elf_read.SHT_NOBITS) return l.fail(error.Unsupported, "{s}: {s}: code without contents", .{ l.title(fi), s.name });
        try outs[@backingInt(class)].pieces.append(arena, .{ .file = @intCast(fi), .section = @intCast(si) });
    };
    // One slot per symbol whose address is loaded through the global offset table.
    var got: std.AutoArrayHashMapUnmanaged(Place, void) = .empty;
    for (l.files.items, 0..) |f, fi| for (f.object.sections) |s| {
        if (classOf(s) == null) continue;
        for (s.relocs) |r| switch (r.kind) {
            9, 41, 42 => try got.put(arena, target(l, @intCast(fi), r.symbol) orelse .{ .file = @intCast(fi), .symbol = r.symbol }, {}),
            else => {},
        };
    };

    // Addresses. File offset and address agree modulo the page size, so segments share file pages.
    var offset: u64 = 64 + 56 * 4;
    var address = l.opts.base + offset;
    const limit = l.opts.max_image;
    for (&outs, 0..) |*o, class| {
        // `.bss` goes on where `.data` ends.
        if (class == @backingInt(Class.text) or class == @backingInt(Class.data)) address = std.mem.alignForward(u64, address, page) + offset % page;
        for (o.pieces.items) |p| o.alignment = @max(o.alignment, l.files.items[p.file].object.sections[p.section].alignment);
        if (class == @backingInt(Class.data)) o.alignment = @max(o.alignment, 8);
        const start = std.mem.alignForward(u64, address, o.alignment);
        if (class != @backingInt(Class.bss)) offset += start - address;
        o.address = start;
        o.offset = offset;
        address = start;
        for (o.pieces.items) |p| {
            const f = l.files.items[p.file];
            const s = f.object.sections[p.section];
            address = std.mem.alignForward(u64, address, s.alignment);
            f.address[p.section] = address;
            if (s.size > limit or address + s.size - l.opts.base > limit) return l.fail(error.TooLarge, "the image is larger than {d} bytes", .{limit});
            address += s.size;
            if (std.mem.eql(u8, s.name, stack_map_section)) {
                if (l.stack_maps[0] == 0) l.stack_maps[0] = f.address[p.section];
                l.stack_maps[1] = address;
            }
        }
        if (class == @backingInt(Class.data)) {
            address = std.mem.alignForward(u64, address, 8);
            address += 8 * got.count();
        }
        o.size = address - start;
        if (class != @backingInt(Class.bss)) offset += o.size;
    }
    const got_at = outs[2].address + outs[2].size - 8 * got.count();

    var image: std.ArrayList(u8) = .empty;
    errdefer image.deinit(gpa);
    try image.appendNTimes(gpa, 0, @intCast(offset));
    for (outs[0..3]) |o| for (o.pieces.items) |p| {
        const f = l.files.items[p.file];
        const s = f.object.sections[p.section];
        const at: usize = @intCast(f.address[p.section] - o.address + o.offset);
        // Zero-filled read-only sections keep their zeros.
        @memcpy(image.items[at..][0..s.data.len], s.data);
    };
    for (outs[0..3]) |o| for (o.pieces.items) |p| {
        const f = l.files.items[p.file];
        const at: usize = @intCast(f.address[p.section] - o.address + o.offset);
        const s = f.object.sections[p.section];
        for (s.relocs) |r| try relocate(l, p, r, image.items[at..][0..s.data.len], &got, got_at);
    };
    for (got.keys(), 0..) |g, i| {
        const at: usize = @intCast(got_at - outs[2].address + outs[2].offset + 8 * i);
        std.mem.writeInt(u64, image.items[at..][0..8], addressOf(l, g), .little);
    }

    try writeSymbols(gpa, l, &outs, &image);
    writeHeaders(l, &outs, image.items);
    return image.toOwnedSlice(gpa);
}

/// The definition symbol `index` of `file` stands for; null for a weak one that nobody defines.
fn target(l: *const Linker, file: u32, index: u32) ?Place {
    const s = l.files.items[file].object.symbols[index];
    if (s.binding == .local) return .{ .file = file, .symbol = index };
    return l.defined.get(s.name);
}

fn addressOf(l: *const Linker, p: Place) u64 {
    const f = l.files.items[p.file];
    const s = f.object.symbols[p.symbol];
    return switch (s.place) {
        .section => |i| f.address[i] + s.value,
        .absolute => s.value,
        .undefined, .common => for (stack_map_marks, l.stack_maps) |n, a| {
            if (std.mem.eql(u8, s.name, n)) break a;
        } else 0, // an undefined weak symbol
    };
}

fn relocate(l: *Linker, p: Piece, r: elf_read.Reloc, code: []u8, got: *const std.AutoArrayHashMapUnmanaged(Place, void), got_at: u64) Error!void {
    const f = l.files.items[p.file];
    const sym = f.object.symbols[r.symbol];
    const sec = f.object.sections[p.section];
    const width: usize = switch (r.kind) {
        0 => return,
        1, 24 => 8, // R_X86_64_64, PC64
        2, 4, 9, 10, 11, 41, 42 => 4, // PC32, PLT32, GOTPCREL, 32, 32S, GOTPCRELX, REX_GOTPCRELX
        else => return l.fail(error.Unsupported, "{s}: {s}+0x{x}: relocation type {d} is not supported", .{ l.title(p.file), sec.name, r.offset, r.kind }),
    };
    if (code.len < width or r.offset > code.len - width) return l.fail(error.InvalidInput, "{s}: {s}+0x{x}: relocation outside of the section", .{ l.title(p.file), sec.name, r.offset });
    const to: Place = target(l, p.file, r.symbol) orelse .{ .file = p.file, .symbol = r.symbol };
    const t = l.files.items[to.file].object.symbols[to.symbol];
    if (t.place == .section and classOf(l.files.items[to.file].object.sections[t.place.section]) == null)
        return l.fail(error.InvalidInput, "{s}: {s}+0x{x}: '{s}' is in a section that is not loaded", .{ l.title(p.file), sec.name, r.offset, sym.name });
    const place: i128 = f.address[p.section] + r.offset;
    const value: i128 = switch (r.kind) {
        9, 41, 42 => got_at + 8 * @as(u64, got.getIndex(to).?),
        else => addressOf(l, to),
    };
    const relative = r.kind != 1 and r.kind != 10 and r.kind != 11;
    const v = value + r.addend - (if (relative) place else 0);
    const at = code[@intCast(r.offset)..][0..width];
    const fits = switch (r.kind) {
        1 => v >= 0 and v <= std.math.maxInt(u64),
        24 => v >= std.math.minInt(i64) and v <= std.math.maxInt(i64),
        10 => v >= 0 and v <= std.math.maxInt(u32),
        else => v >= std.math.minInt(i32) and v <= std.math.maxInt(i32),
    };
    if (!fits) return l.fail(error.RelocationOverflow, "{s}: {s}+0x{x}: '{s}' is out of reach for a relocation of type {d}", .{ l.title(p.file), sec.name, r.offset, sym.name, r.kind });
    const bits: u64 = @truncate(@as(u128, @bitCast(v)));
    if (width == 8) std.mem.writeInt(u64, at[0..8], bits, .little) else std.mem.writeInt(u32, at[0..4], @truncate(bits), .little);
}

fn put(comptime T: type, bytes: []u8, at: usize, v: T) void {
    std.mem.writeInt(T, bytes[at..][0..@sizeOf(T)], v, .little);
}

/// Symbol table, its strings and the section headers, for tools that look at the file.
fn writeSymbols(gpa: std.mem.Allocator, l: *Linker, outs: []const Output, image: *std.ArrayList(u8)) Error!void {
    var strings: std.ArrayList(u8) = .empty;
    try strings.append(l.arena, 0);
    try image.appendNTimes(gpa, 0, @intCast(std.mem.alignForward(u64, image.items.len, 8) - image.items.len));
    const table = image.items.len;
    try image.appendNTimes(gpa, 0, 24);
    var it = l.defined.iterator();
    while (it.next()) |e| {
        const f = l.files.items[e.value_ptr.file];
        const s = f.object.symbols[e.value_ptr.symbol];
        const section: u16 = switch (s.place) {
            .section => |i| @as(u16, @backingInt(classOf(f.object.sections[i]) orelse continue)) + 1,
            else => 0xfff1,
        };
        var b: [24]u8 = @splat(0);
        put(u32, &b, 0, std.math.cast(u32, strings.items.len) orelse return error.TooLarge);
        b[4] = @as(u8, if (s.binding == .weak) 2 else 1) << 4 | s.kind;
        put(u16, &b, 6, section);
        put(u64, &b, 8, addressOf(l, e.value_ptr.*));
        put(u64, &b, 16, s.size);
        try image.appendSlice(gpa, &b);
        try strings.appendSlice(l.arena, e.key_ptr.*);
        try strings.append(l.arena, 0);
    }
    const table_len = image.items.len - table;
    const strings_at = image.items.len;
    try image.appendSlice(gpa, strings.items);
    const names = "\x00.rodata\x00.text\x00.data\x00.bss\x00.symtab\x00.strtab\x00.shstrtab\x00";
    const names_at = image.items.len;
    try image.appendSlice(gpa, names);
    try image.appendNTimes(gpa, 0, @intCast(std.mem.alignForward(u64, image.items.len, 8) - image.items.len));
    const heads = image.items.len;
    try image.appendNTimes(gpa, 0, 64 * 8);
    const h = image.items[heads..];
    const head = struct {
        fn f(b: []u8, name: []const u8, kind: u32, flags: u64, addr: u64, off: u64, size: u64, linked: u32, info: u32, alignment: u64, entry: u64) void {
            put(u32, b, 0, @intCast(std.mem.indexOf(u8, names, name).?));
            put(u32, b, 4, kind);
            put(u64, b, 8, flags);
            put(u64, b, 16, addr);
            put(u64, b, 24, off);
            put(u64, b, 32, size);
            put(u32, b, 40, linked);
            put(u32, b, 44, info);
            put(u64, b, 48, alignment);
            put(u64, b, 56, entry);
        }
    }.f;
    const flags = [_]u64{ 2, 6, 3, 3 };
    for (outs, flags, 1..) |o, fl, i| head(h[64 * i ..], o.name, if (i == 4) 8 else 1, fl, o.address, o.offset, o.size, 0, 0, o.alignment, 0);
    head(h[64 * 5 ..], ".symtab", 2, 0, 0, table, table_len, 6, 1, 8, 24);
    head(h[64 * 6 ..], ".strtab", 3, 0, 0, strings_at, strings.items.len, 0, 0, 1, 0);
    head(h[64 * 7 ..], ".shstrtab", 3, 0, 0, names_at, names.len, 0, 0, 1, 0);
    put(u64, image.items, 40, heads);
}

fn writeHeaders(l: *const Linker, outs: []const Output, b: []u8) void {
    @memcpy(b[0..7], "\x7fELF\x02\x01\x01");
    put(u16, b, 16, 2); // ET_EXEC
    put(u16, b, 18, 62);
    put(u32, b, 20, 1);
    put(u64, b, 24, addressOf(l, l.defined.get(l.opts.entry).?));
    put(u64, b, 32, 64);
    put(u16, b, 52, 64);
    put(u16, b, 54, 56);
    put(u16, b, 56, 4);
    put(u16, b, 58, 64);
    put(u16, b, 60, 8);
    put(u16, b, 62, 7);
    const segment = struct {
        fn f(p: []u8, kind: u32, flags: u32, off: u64, addr: u64, file: u64, mem: u64, alignment: u64) void {
            put(u32, p, 0, kind);
            put(u32, p, 4, flags);
            put(u64, p, 8, off);
            put(u64, p, 16, addr);
            put(u64, p, 24, addr);
            put(u64, p, 32, file);
            put(u64, p, 40, mem);
            put(u64, p, 48, alignment);
        }
    }.f;
    const ro = outs[0].offset + outs[0].size;
    segment(b[64..], 1, 4, 0, l.opts.base, ro, ro, page);
    segment(b[64 + 56 ..], if (outs[1].size > 0) 1 else 0, 5, outs[1].offset, outs[1].address, outs[1].size, outs[1].size, page);
    const end = outs[3].address + outs[3].size;
    segment(b[64 + 112 ..], if (end > outs[2].address) 1 else 0, 6, outs[2].offset, outs[2].address, outs[2].size, end - outs[2].address, page);
    segment(b[64 + 168 ..], 0x6474_e551, 6, 0, 0, 0, 0, 16); // PT_GNU_STACK
}

const testing = std.testing;
const builtin = @import("builtin");
const image_mod = @import("../object/image.zig");
const elf = @import("../object/elf.zig");
const target_mod = @import("../target/target.zig");

const Def = struct { name: []const u8, section: u32 = 0, offset: u64 = 0 };
const Fix = struct { section: u32 = 0, at: u64, kind: image_mod.FixupKind, to: []const u8, addend: i64 = 0 };

/// Sections 0 to 3: code, constants, data, zero-filled storage.
fn makeObject(alloc: std.mem.Allocator, code: []const u8, rodata: []const u8, data: []const u8, bss: u64, defs: []const Def, fixes: []const Fix) ![]u8 {
    var img = image_mod.EncodedImage.init(alloc, target_mod.Target.x86_64_linux);
    defer img.deinit();
    for ([_]image_mod.SectionKind{ .text, .rodata, .data, .bss }, [_][]const u8{ code, rodata, data, "" }, [_][]const u8{ ".text", ".rodata", ".data", ".bss" }) |kind, bytes, name| {
        const i = try img.addSection(kind, name, 8);
        try img.sections.items[i].bytes.appendSlice(alloc, bytes);
    }
    img.sections.items[3].zero_fill_size = bss;
    var names: std.StringHashMapUnmanaged(u32) = .empty;
    defer names.deinit(alloc);
    for (defs) |d| try names.put(alloc, d.name, try img.addSymbol(.{ .name = d.name, .binding = .global, .section_index = d.section, .offset = d.offset }));
    for (fixes) |f| {
        const slot = try names.getOrPut(alloc, f.to);
        if (!slot.found_existing) slot.value_ptr.* = try img.addSymbol(.{ .name = f.to, .binding = .extern_undef });
        try img.fixups.append(alloc, .{ .section_index = f.section, .offset = f.at, .kind = f.kind, .target_symbol = slot.value_ptr.*, .addend = f.addend });
    }
    return elf.writeObject(alloc, &img);
}

/// `call value; mov edi, eax; mov eax, 60; syscall`: ends the process with what `value` returns.
fn startObject(alloc: std.mem.Allocator) ![]u8 {
    return makeObject(alloc, "\xe8\x00\x00\x00\x00\x89\xc7\xb8\x3c\x00\x00\x00\x0f\x05", "", "", 0, &.{.{ .name = "_start" }}, &.{.{ .at = 1, .kind = .x86_64_plt32, .to = "value", .addend = -4 }});
}

test "L02 a static executable from an object and an archive: extraction, every kind of section and reference, run on Linux" {
    const alloc = testing.allocator;
    const start = try startObject(alloc);
    defer alloc.free(start);
    // value: rax = [table + 8 by way of a pointer in the data] + [count by way of the GOT] + [room]
    const value = try makeObject(alloc, "\x48\x8b\x05\x00\x00\x00\x00" ++ // mov rax, [rip + pointer]
        "\x8b\x00" ++ // mov eax, [rax]
        "\x48\x8b\x0d\x00\x00\x00\x00" ++ // mov rcx, [rip + count@GOTPCREL]
        "\x03\x01" ++ // add eax, [rcx]
        "\x03\x05\x00\x00\x00\x00" ++ // add eax, [rip + room]
        "\xc3", "\x05\x00\x00\x00\x00\x00\x00\x00\x1e\x00\x00\x00", "\x00\x00\x00\x00\x00\x00\x00\x00", 4096, &.{
        .{ .name = "value" }, .{ .name = "table", .section = 1 }, .{ .name = "pointer", .section = 2 }, .{ .name = "room", .section = 3, .offset = 4000 },
    }, &.{
        .{ .at = 3, .kind = .x86_64_pc32, .to = "pointer", .addend = -4 },
        .{ .at = 12, .kind = .x86_64_gotpcrel, .to = "count", .addend = -4 },
        .{ .at = 20, .kind = .x86_64_pc32, .to = "room", .addend = -4 },
        .{ .section = 2, .at = 0, .kind = .abs64, .to = "table", .addend = 8 },
    });
    defer alloc.free(value);
    const count = try makeObject(alloc, "", "", "\x0c\x00\x00\x00", 0, &.{.{ .name = "count", .section = 2 }}, &.{});
    defer alloc.free(count);
    const unused = try makeObject(alloc, "\xe8\x00\x00\x00\x00", "", "", 0, &.{.{ .name = "unused" }}, &.{.{ .at = 1, .kind = .x86_64_pc32, .to = "nowhere" }});
    defer alloc.free(unused);
    // `count` comes before the member that needs it: the archive is searched again.
    const lib = try archive.write(alloc, .gnu, &.{ .{ .name = "count.o", .data = count }, .{ .name = "unused.o", .data = unused }, .{ .name = "value.o", .data = value } });
    defer alloc.free(lib);
    var diag: Diagnostic = .{};
    const inputs = [_]Input{ .{ .name = "lib.a", .bytes = lib }, .{ .name = "start.o", .bytes = start } };
    const exe = link(alloc, &inputs, .{}, &diag) catch |e| {
        std.debug.print("{s}\n", .{diag.text()});
        return e;
    };
    defer alloc.free(exe);
    const again = try link(alloc, &inputs, .{}, &diag);
    defer alloc.free(again);
    try testing.expectEqualSlices(u8, exe, again);

    // The segments: page offsets agree, nothing is both writable and executable, no two overlap.
    const get = struct {
        fn f(comptime T: type, b: []const u8, at: usize) T {
            return std.mem.readInt(T, b[at..][0..@sizeOf(T)], .little);
        }
    }.f;
    try testing.expectEqual(2, get(u16, exe, 16));
    var end: u64 = 0;
    var entry_seen = false;
    for (0..4) |i| {
        const p = exe[64 + 56 * i ..][0..56];
        const flags = get(u32, p, 4);
        try testing.expect(flags & 3 != 3);
        if (get(u32, p, 0) != 1) continue;
        const addr = get(u64, p, 16);
        try testing.expectEqual(addr % page, get(u64, p, 8) % page);
        try testing.expect(get(u64, p, 32) <= get(u64, p, 40) and get(u64, p, 8) + get(u64, p, 32) <= exe.len);
        try testing.expect(addr / page * page >= end);
        end = addr + get(u64, p, 40);
        const entry = get(u64, exe, 24);
        if (flags & 1 != 0 and entry >= addr and entry < end) entry_seen = true;
    }
    try testing.expect(entry_seen);
    try testing.expect(std.mem.indexOf(u8, exe, "value\x00") != null and std.mem.indexOf(u8, exe, "unused") == null);

    if (builtin.os.tag != .linux or builtin.cpu.arch != .x86_64) return;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "app", .data = exe, .flags = .{ .permissions = .executable_file } });
    const r = try std.process.run(alloc, testing.io, .{ .argv = &.{"./app"}, .cwd = .{ .dir = tmp.dir } });
    defer alloc.free(r.stdout);
    defer alloc.free(r.stderr);
    try testing.expectEqual(std.process.Child.Term{ .exited = 30 + 12 }, r.term);
}

test "L02 what cannot be linked is refused by name" {
    const alloc = testing.allocator;
    const start = try startObject(alloc);
    defer alloc.free(start);
    const ret = try makeObject(alloc, "\xc3", "", "", 0, &.{.{ .name = "value" }}, &.{});
    defer alloc.free(ret);
    const far = try makeObject(alloc, "\xe8\x00\x00\x00\x00", "", "", 3 << 30, &.{ .{ .name = "value" }, .{ .name = "end", .section = 3, .offset = 3 << 30 } }, &.{.{ .at = 1, .kind = .x86_64_pc32, .to = "end", .addend = -4 }});
    defer alloc.free(far);
    var img = image_mod.EncodedImage.init(alloc, target_mod.Target.aarch64_linux);
    defer img.deinit();
    const arm = try elf.writeObject(alloc, &img);
    defer alloc.free(arm);
    const wrong = try alloc.dupe(u8, ret); // a thread-local section
    defer alloc.free(wrong);
    const shoff: usize = @intCast(std.mem.readInt(u64, ret[40..48], .little));
    for (0..std.mem.readInt(u16, ret[60..62], .little)) |i| {
        const flags = shoff + 64 * i + 8;
        if (std.mem.readInt(u64, ret[flags..][0..8], .little) == 6) std.mem.writeInt(u64, wrong[flags..][0..8], 6 | elf_read.SHF_TLS, .little);
    }
    // An index that promises a name its member does not define.
    const lib = try archive.write(alloc, .gnu, &.{.{ .name = "ret.o", .data = ret }});
    defer alloc.free(lib);
    const liar = try alloc.dupe(u8, lib);
    defer alloc.free(liar);
    liar[std.mem.indexOf(u8, liar, "value").?] = 'w';
    const Case = struct { in: []const []const u8, e: Error, says: []const u8, opts: Options = .{} };
    for ([_]Case{
        .{ .in = &.{}, .e = error.MissingInputs, .says = "nothing" },
        .{ .in = &.{"text"}, .e = error.InvalidInput, .says = "neither" },
        .{ .in = &.{start}, .e = error.UndefinedSymbol, .says = "'value' is not defined, needed by 0.o" },
        .{ .in = &.{ret}, .e = error.UndefinedSymbol, .says = "'_start'" },
        .{ .in = &.{ start, ret, ret }, .e = error.DuplicateSymbol, .says = "'value' is defined in 1.o and in 2.o" },
        .{ .in = &.{ start, arm }, .e = error.Unsupported, .says = "not an x86-64" },
        .{ .in = &.{ start, wrong }, .e = error.Unsupported, .says = "thread-local" },
        .{ .in = &.{ start, far }, .e = error.TooLarge, .says = "larger" },
        .{ .in = &.{ start, far }, .e = error.RelocationOverflow, .says = "'end' is out of reach", .opts = .{ .max_image = 8 << 30 } },
        .{ .in = &.{ start, liar }, .e = error.UndefinedSymbol, .says = "'value'" },
        .{ .in = &.{liar}, .e = error.InvalidInput, .says = "promises 'walue'", .opts = .{ .entry = "walue" } },
        .{ .in = &.{far}, .e = error.InvalidInput, .says = "'end' is not in code", .opts = .{ .entry = "end" } },
        .{ .in = &.{ start, ret }, .e = error.InvalidInput, .says = "base", .opts = .{ .base = 0x40_0001 } },
    }) |c| {
        var inputs: [3]Input = undefined;
        for (c.in, 0..) |b, i| inputs[i] = .{ .name = ([_][]const u8{ "0.o", "1.o", "2.o" })[i], .bytes = b };
        var diag: Diagnostic = .{};
        errdefer std.debug.print("case {s}: {s}\n", .{ c.says, diag.text() });
        try testing.expectError(c.e, link(alloc, inputs[0..c.in.len], c.opts, &diag));
        try testing.expect(std.mem.indexOf(u8, diag.text(), c.says) != null);
    }
}

test "L02 damaged objects never crash the linker" {
    const alloc = testing.allocator;
    const start = try startObject(alloc);
    defer alloc.free(start);
    const value = try makeObject(alloc, "\x48\x8b\x05\x00\x00\x00\x00\xc3", "\x05\x00\x00\x00", "\x00\x00\x00\x00\x00\x00\x00\x00", 64, &.{
        .{ .name = "value" }, .{ .name = "table", .section = 1 }, .{ .name = "room", .section = 3, .offset = 40 },
    }, &.{
        .{ .at = 3, .kind = .x86_64_gotpcrel, .to = "room", .addend = -4 },
        .{ .section = 2, .at = 0, .kind = .abs64, .to = "table" },
    });
    defer alloc.free(value);
    const bad = try alloc.dupe(u8, value);
    defer alloc.free(bad);
    var linked: usize = 0;
    var refused: usize = 0;
    for (0..value.len) |i| for ([_]u8{ 0xff, 0x7f, 0, value[i] +% 1, value[i] ^ 0x40 }) |v| {
        bad[i] = v;
        defer bad[i] = value[i];
        var diag: Diagnostic = .{};
        const exe = link(alloc, &.{ .{ .name = "start.o", .bytes = start }, .{ .name = "bad.o", .bytes = bad } }, .{ .max_image = 1 << 20 }, &diag) catch {
            try testing.expect(diag.len > 0);
            refused += 1;
            continue;
        };
        alloc.free(exe);
        linked += 1;
    };
    try testing.expect(linked > 0 and refused > 200);
}

test "M06/R02 the marks around the stack maps" {
    const alloc = testing.allocator;
    const start = try startObject(alloc);
    defer alloc.free(start);
    // value: rax = &__stop_hadron_gcmap - &__start_hadron_gcmap
    const code = "\x48\x8d\x05\x00\x00\x00\x00" ++ "\x48\x8d\x0d\x00\x00\x00\x00" ++ "\x48\x29\xc8\xc3";
    const value = try makeObject(alloc, code, "", "", 0, &.{.{ .name = "value" }}, &.{
        .{ .at = 3, .kind = .x86_64_pc32, .to = stack_map_marks[1], .addend = -4 },
        .{ .at = 10, .kind = .x86_64_pc32, .to = stack_map_marks[0], .addend = -4 },
    });
    defer alloc.free(value);
    var maps: [2][]u8 = undefined;
    for (&maps, [_][]const u8{ "FIRST-MAP---", "SECOND-MAP--" }) |*m, text| {
        var img = image_mod.EncodedImage.init(alloc, target_mod.Target.x86_64_linux);
        defer img.deinit();
        // Constants in between: the maps still lie next to each other.
        for ([_]image_mod.SectionKind{ .text, .stack_map, .rodata }, [_][]const u8{ "\xc3", text, "constant" }) |kind, bytes| {
            const i = try img.addSection(kind, "section", 4);
            try img.sections.items[i].bytes.appendSlice(alloc, bytes);
        }
        m.* = try elf.writeObject(alloc, &img);
    }
    defer for (maps) |m| alloc.free(m);
    var diag: Diagnostic = .{};
    // Without any map the marks stay undefined, as for other linkers.
    try testing.expectError(error.UndefinedSymbol, link(alloc, &.{ .{ .name = "start.o", .bytes = start }, .{ .name = "value.o", .bytes = value } }, .{}, &diag));
    const exe = try link(alloc, &.{ .{ .name = "start.o", .bytes = start }, .{ .name = "value.o", .bytes = value }, .{ .name = "a.o", .bytes = maps[0] }, .{ .name = "b.o", .bytes = maps[1] } }, .{}, &diag);
    defer alloc.free(exe);
    try testing.expect(std.mem.indexOf(u8, exe, "FIRST-MAP---SECOND-MAP--") != null);
    // File offsets and addresses differ by whole pages, so the distances can be read from the file.
    const at = std.mem.indexOf(u8, exe, code[0..3]).?;
    const stop = std.mem.readInt(i32, exe[at + 3 ..][0..4], .little) + 7;
    const first = std.mem.readInt(i32, exe[at + 10 ..][0..4], .little) + 14;
    try testing.expectEqual(24, stop - first);
}
