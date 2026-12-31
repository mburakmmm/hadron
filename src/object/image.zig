const std = @import("std");
const target_mod = @import("../target/target.zig");

pub const WriterError = error{
    StringTooLong,
    InvalidAlignment,
    OffsetOverflow,
    OutOfMemory,
};

/// Explicit-endianness binary writer for object and image emission (never dumps host struct memory).
pub const ByteWriter = struct {
    allocator: std.mem.Allocator,
    endian: target_mod.Endian,
    bytes: std.ArrayList(u8) = .empty,

    pub fn init(allocator: std.mem.Allocator, endian: target_mod.Endian) ByteWriter {
        return .{ .allocator = allocator, .endian = endian };
    }

    pub fn deinit(self: *ByteWriter) void {
        self.bytes.deinit(self.allocator);
    }

    pub fn currentOffset(self: *const ByteWriter) WriterError!u32 {
        return std.math.cast(u32, self.bytes.items.len) orelse error.OffsetOverflow;
    }

    pub fn writeBytes(self: *ByteWriter, data: []const u8) error{OutOfMemory}!void {
        try self.bytes.appendSlice(self.allocator, data);
    }

    pub fn writeZeros(self: *ByteWriter, count: usize) error{OutOfMemory}!void {
        try self.bytes.appendNTimes(self.allocator, 0, count);
    }

    pub fn writeU8(self: *ByteWriter, v: u8) error{OutOfMemory}!void {
        try self.bytes.append(self.allocator, v);
    }

    pub fn writeU16(self: *ByteWriter, v: u16) error{OutOfMemory}!void {
        var buf: [2]u8 = undefined;
        std.mem.writeInt(u16, &buf, v, self.endian);
        try self.bytes.appendSlice(self.allocator, &buf);
    }

    pub fn writeU32(self: *ByteWriter, v: u32) error{OutOfMemory}!void {
        var buf: [4]u8 = undefined;
        std.mem.writeInt(u32, &buf, v, self.endian);
        try self.bytes.appendSlice(self.allocator, &buf);
    }

    pub fn writeI32(self: *ByteWriter, v: i32) error{OutOfMemory}!void {
        var buf: [4]u8 = undefined;
        std.mem.writeInt(i32, &buf, v, self.endian);
        try self.bytes.appendSlice(self.allocator, &buf);
    }

    pub fn writeU64(self: *ByteWriter, v: u64) error{OutOfMemory}!void {
        var buf: [8]u8 = undefined;
        std.mem.writeInt(u64, &buf, v, self.endian);
        try self.bytes.appendSlice(self.allocator, &buf);
    }

    pub fn writeFixedStr(self: *ByteWriter, comptime len: usize, s: []const u8) error{ StringTooLong, OutOfMemory }!void {
        if (s.len > len) return error.StringTooLong;
        var buf: [len]u8 = @splat(0);
        @memcpy(buf[0..s.len], s);
        try self.bytes.appendSlice(self.allocator, &buf);
    }

    pub fn padTo(self: *ByteWriter, alignment: u32) error{ InvalidAlignment, OutOfMemory }!void {
        if (alignment == 0 or !std.math.isPowerOfTwo(alignment)) return error.InvalidAlignment;
        const mask: usize = alignment - 1;
        const cur = self.bytes.items.len;
        const padded = (cur + mask) & ~mask;
        if (padded > cur) {
            try self.writeZeros(padded - cur);
        }
    }

    pub fn toOwnedSlice(self: *ByteWriter) error{OutOfMemory}![]u8 {
        return self.bytes.toOwnedSlice(self.allocator);
    }
};

pub const SectionKind = enum {
    text,
    rodata,
    data,
    bss,
    /// Thread-local: what every thread starts with, and on Mach-O the descriptors that stand for the variables.
    tdata,
    tbss,
    tvars,
    /// Unwind tables: DWARF, the entries of Mach-O, and those of Windows with what they refer to.
    eh_frame,
    compact_unwind,
    pdata,
    xdata,
    /// What `codegen/stack_map.zig` writes.
    stack_map,
    /// Line tables: DWARF, and CodeView on COFF.
    debug_line,
    debug_info,
    debug_abbrev,
    codeview,

    pub fn isDebug(self: SectionKind) bool {
        return switch (self) {
            .debug_line, .debug_info, .debug_abbrev, .codeview => true,
            else => false,
        };
    }

    pub fn isZeroFill(self: SectionKind) bool {
        return self == .bss or self == .tbss;
    }
};

pub const SymbolBinding = enum {
    local,
    global,
    extern_undef,
};

pub const SymbolVisibility = enum {
    default,
    hidden,
};

pub const FixupKind = enum {
    aarch64_branch26,
    aarch64_page21,
    aarch64_pageoff12,
    aarch64_got_load_page21,
    aarch64_got_load_pageoff12,
    x86_64_pc32,
    x86_64_plt32,
    x86_64_gotpcrel,
    abs64,
    /// Distance from the field to the target, which must be defined in the image.
    pcrel32,
    pcrel64,
    /// COFF: address from the start of the image.
    image_rel32,
    /// ELF: 32-bit offset from the start of the target's section.
    section_off32,
    /// COFF: 16-bit number of the target's section.
    section_index16,
    // Thread-local variables.
    x86_64_tlsgd,
    x86_64_gottpoff,
    x86_64_tpoff32,
    x86_64_secrel32,
    aarch64_tlvp_page21,
    aarch64_tlvp_pageoff12,
    aarch64_tprel_hi12,
    aarch64_tprel_lo12,
    aarch64_gottprel_page21,
    aarch64_gottprel_lo12,
    aarch64_tlsdesc_page21,
    aarch64_tlsdesc_ld64,
    aarch64_tlsdesc_add,
    aarch64_tlsdesc_call,

    pub fn width(self: FixupKind) u32 {
        return switch (self) {
            .abs64, .pcrel64 => 8,
            .section_index16 => 2,
            else => 4,
        };
    }
};

pub const Section = struct {
    kind: SectionKind,
    name: []const u8,
    align_bytes: u32,
    bytes: std.ArrayList(u8) = .empty,
    zero_fill_size: u64 = 0,

    pub fn logicalSize(self: *const Section) u64 {
        return if (self.kind.isZeroFill()) self.zero_fill_size else self.bytes.items.len;
    }

    pub fn deinit(self: *Section, allocator: std.mem.Allocator) void {
        self.bytes.deinit(allocator);
    }
};

pub const Symbol = struct {
    name: []const u8,
    binding: SymbolBinding,
    visibility: SymbolVisibility = .default,
    is_tls: bool = false,
    section_index: ?u32 = null,
    offset: u64 = 0,
    size: u64 = 0,
};

pub const Fixup = struct {
    section_index: u32,
    offset: u64,
    kind: FixupKind,
    target_symbol: u32,
    addend: i64 = 0,
};

pub const ImageError = error{
    InvalidAlignment,
    InvalidImage,
    FixupOutOfBounds,
    DuplicateSymbol,
    InvalidSymbol,
    OutOfMemory,
};

/// Format-neutral compiled image containing sections, symbols, and symbolic fixups.
pub const EncodedImage = struct {
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    sections: std.ArrayList(Section) = .empty,
    symbols: std.ArrayList(Symbol) = .empty,
    fixups: std.ArrayList(Fixup) = .empty,

    pub fn init(allocator: std.mem.Allocator, target: target_mod.Target) EncodedImage {
        return .{
            .allocator = allocator,
            .target = target,
        };
    }

    pub fn deinit(self: *EncodedImage) void {
        for (self.sections.items) |*sec| sec.deinit(self.allocator);
        self.sections.deinit(self.allocator);
        self.symbols.deinit(self.allocator);
        self.fixups.deinit(self.allocator);
    }

    pub fn addSection(self: *EncodedImage, kind: SectionKind, name: []const u8, align_bytes: u32) !u32 {
        const idx = std.math.cast(u32, self.sections.items.len) orelse return error.InvalidImage;
        try self.sections.append(self.allocator, .{
            .kind = kind,
            .name = name,
            .align_bytes = align_bytes,
        });
        return idx;
    }

    pub fn addSymbol(self: *EncodedImage, sym: Symbol) !u32 {
        const idx = std.math.cast(u32, self.symbols.items.len) orelse return error.InvalidSymbol;
        try self.symbols.append(self.allocator, sym);
        return idx;
    }

    pub fn addFixup(self: *EncodedImage, fixup: Fixup) !void {
        try self.fixups.append(self.allocator, fixup);
    }

    pub fn validate(self: *const EncodedImage) ImageError!void {
        for (self.sections.items) |sec| {
            if (sec.name.len == 0) return error.InvalidImage;
            if (sec.align_bytes == 0 or !std.math.isPowerOfTwo(sec.align_bytes)) {
                return error.InvalidAlignment;
            }
            if (sec.kind.isZeroFill() and sec.bytes.items.len > 0) return error.InvalidImage;
            if (!sec.kind.isZeroFill() and sec.zero_fill_size > 0) return error.InvalidImage;
        }

        var seen_names = std.StringHashMap(void).init(self.allocator);
        defer seen_names.deinit();

        for (self.symbols.items) |sym| {
            if (sym.name.len == 0) return error.InvalidSymbol;
            if (seen_names.contains(sym.name)) return error.DuplicateSymbol;
            try seen_names.put(sym.name, {});

            switch (sym.binding) {
                .extern_undef => {
                    if (sym.section_index != null or sym.offset != 0) return error.InvalidSymbol;
                },
                .local, .global => {
                    const sec_idx = sym.section_index orelse return error.InvalidSymbol;
                    if (sec_idx >= self.sections.items.len) return error.InvalidSymbol;
                    const logical_len = self.sections.items[sec_idx].logicalSize();
                    if (sym.offset > logical_len) return error.InvalidSymbol;
                },
            }
        }

        for (self.fixups.items) |fix| {
            if (fix.section_index >= self.sections.items.len) return error.InvalidImage;
            const sec = &self.sections.items[fix.section_index];
            if (sec.kind.isZeroFill()) return error.FixupOutOfBounds;
            if (fix.target_symbol >= self.symbols.items.len) return error.InvalidSymbol;
            const end = std.math.add(u64, fix.offset, fix.kind.width()) catch return error.FixupOutOfBounds;
            if (end > sec.bytes.items.len) return error.FixupOutOfBounds;
        }
    }
};

test "ByteWriter and EncodedImage validation (positive and negative cases)" {
    var bw = ByteWriter.init(std.testing.allocator, .little);
    defer bw.deinit();
    try bw.writeU32(0xfeedfacf);
    try bw.writeFixedStr(8, "__TEXT");
    try bw.padTo(16);
    try std.testing.expectEqual(@as(usize, 16), bw.bytes.items.len);
    try std.testing.expectError(error.StringTooLong, bw.writeFixedStr(4, "TOOLONG"));
    try std.testing.expectError(error.InvalidAlignment, bw.padTo(3));

    var img = EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_macos);
    defer img.deinit();
    const s_text = try img.addSection(.text, "__text", 4);
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{ 0x1f, 0x20, 0x03, 0xd5 });
    const s_bss = try img.addSection(.bss, "__bss", 8);
    img.sections.items[s_bss].zero_fill_size = 16;

    const sym_fn = try img.addSymbol(.{ .name = "fn0", .binding = .global, .section_index = s_text, .offset = 0 });
    _ = try img.addSymbol(.{ .name = "bss0", .binding = .local, .section_index = s_bss, .offset = 8 });
    try img.validate();

    // Fixup out of bounds rejected.
    try img.addFixup(.{ .section_index = s_text, .offset = 2, .kind = .aarch64_branch26, .target_symbol = sym_fn });
    try std.testing.expectError(error.FixupOutOfBounds, img.validate());
    _ = img.fixups.pop();

    // Duplicate symbol rejected.
    _ = try img.addSymbol(.{ .name = "fn0", .binding = .global, .section_index = s_text, .offset = 0 });
    try std.testing.expectError(error.DuplicateSymbol, img.validate());
}
