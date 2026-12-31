const std = @import("std");
const builtin = @import("builtin");
const target_mod = @import("../target/target.zig");
const image = @import("image.zig");

pub const CoffError = error{
    UnsupportedTarget,
    InvalidImage,
    InvalidAlignment,
    FixupOutOfBounds,
    AddendOutOfRange,
    UnsupportedRelocation,
    RelocationOverflow,
    OffsetOverflow,
    DuplicateSymbol,
    InvalidSymbol,
    StringTooLong,
    OutOfMemory,
};

const IMAGE_FILE_MACHINE_AMD64: u16 = 0x8664;

const IMAGE_SCN_CNT_CODE: u32 = 0x0000_0020;
const IMAGE_SCN_CNT_INITIALIZED_DATA: u32 = 0x0000_0040;
const IMAGE_SCN_CNT_UNINITIALIZED_DATA: u32 = 0x0000_0080;
const IMAGE_SCN_MEM_EXECUTE: u32 = 0x2000_0000;
const IMAGE_SCN_MEM_READ: u32 = 0x4000_0000;
const IMAGE_SCN_MEM_WRITE: u32 = 0x8000_0000;

const IMAGE_REL_AMD64_ADDR64: u16 = 0x0001;
const IMAGE_REL_AMD64_REL32: u16 = 0x0004;

const IMAGE_SYM_UNDEFINED: i16 = 0;
const IMAGE_SYM_TYPE_NULL: u16 = 0x0000;
const IMAGE_SYM_DTYPE_FUNCTION: u16 = 0x0020;
const IMAGE_SYM_CLASS_EXTERNAL: u8 = 2;
const IMAGE_SYM_CLASS_STATIC: u8 = 3;

const COFF_FILE_HDR_SIZE: u32 = 20;
const COFF_SEC_HDR_SIZE: u32 = 40;
const COFF_RELOC_SIZE: u32 = 10;
const COFF_SYM_SIZE: u32 = 18;

const SectionLayout = struct {
    coff_name: []const u8,
    characteristics: u32,
    size_of_raw_data: u32,
    ptr_to_raw_data: u32 = 0,
    ptr_to_relocs: u32 = 0,
    relocs: std.ArrayList(usize) = .empty,
};

fn coffSectionName(kind: image.SectionKind) []const u8 {
    return switch (kind) {
        .text => ".text",
        .rodata => ".rdata",
        .data => ".data",
        .bss => ".bss",
        .tdata => ".tls$",
        .pdata => ".pdata",
        .xdata => ".xdata",
        .stack_map => ".hgcm$m", // linkers sort by what follows `$`: a runtime puts its marks around it
        .codeview => ".debug$S",
        .tbss, .tvars, .eh_frame, .compact_unwind, .debug_line, .debug_info, .debug_abbrev => unreachable, // zeros are in `.tls$` too
    };
}

fn coffSectionAlignFlag(align_bytes: u32) CoffError!u32 {
    if (align_bytes == 0 or !std.math.isPowerOfTwo(align_bytes) or align_bytes > 8192) {
        return error.InvalidAlignment;
    }
    const shift_idx: u32 = @ctz(align_bytes) + 1;
    return shift_idx << 20;
}

fn coffSectionCharacteristics(sec: image.Section) CoffError!u32 {
    const align_flag = try coffSectionAlignFlag(sec.align_bytes);
    return align_flag | switch (sec.kind) {
        .text => IMAGE_SCN_CNT_CODE | IMAGE_SCN_MEM_EXECUTE | IMAGE_SCN_MEM_READ,
        .rodata, .pdata, .xdata, .stack_map => IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ,
        .codeview => IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | 0x0200_0000, // IMAGE_SCN_MEM_DISCARDABLE
        .tbss, .tvars, .eh_frame, .compact_unwind, .debug_line, .debug_info, .debug_abbrev => return error.InvalidImage,
        .data, .tdata => IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE,
        .bss => IMAGE_SCN_CNT_UNINITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE,
    };
}

fn mapRelocType(kind: image.FixupKind) CoffError!u16 {
    return switch (kind) {
        .abs64 => IMAGE_REL_AMD64_ADDR64,
        .x86_64_pc32, .x86_64_plt32, .pcrel32 => IMAGE_REL_AMD64_REL32,
        .image_rel32 => 0x0003, // IMAGE_REL_AMD64_ADDR32NB
        .section_index16 => 0x000a, // IMAGE_REL_AMD64_SECTION
        .x86_64_secrel32 => 0x000b, // IMAGE_REL_AMD64_SECREL
        else => error.UnsupportedRelocation,
    };
}

fn alignUpU32(val: u32, alignment: u32) CoffError!u32 {
    if (val > std.math.maxInt(u32) - (alignment - 1)) return error.OffsetOverflow;
    return (val + alignment - 1) & ~(alignment - 1);
}

fn appendStrtab(strtab: *std.ArrayList(u8), allocator: std.mem.Allocator, name: []const u8) CoffError!u32 {
    const off = std.math.cast(u32, strtab.items.len) orelse return error.OffsetOverflow;
    try strtab.appendSlice(allocator, name);
    try strtab.append(allocator, 0);
    return off;
}

/// Emits a deterministic PE/COFF x86-64 relocatable object file (`.obj`) from an `EncodedImage`.
pub fn writeObject(allocator: std.mem.Allocator, img: *const image.EncodedImage) CoffError![]u8 {
    if (img.target.object_format != .coff or img.target.arch != .x86_64) {
        return error.UnsupportedTarget;
    }
    try img.validate();

    const num_sections = std.math.cast(u16, img.sections.items.len) orelse return error.OffsetOverflow;
    const sec_layouts = try allocator.alloc(SectionLayout, img.sections.items.len);
    defer {
        for (sec_layouts) |*sl| sl.relocs.deinit(allocator);
        allocator.free(sec_layouts);
    }

    for (img.sections.items, 0..) |sec, i| {
        const raw_sz: u32 = if (sec.kind == .bss)
            std.math.cast(u32, sec.zero_fill_size) orelse return error.OffsetOverflow
        else
            std.math.cast(u32, sec.bytes.items.len) orelse return error.OffsetOverflow;
        sec_layouts[i] = .{
            .coff_name = coffSectionName(sec.kind),
            .characteristics = try coffSectionCharacteristics(sec),
            .size_of_raw_data = raw_sz,
        };
    }

    // Group fixups by section and validate relocation kinds upfront.
    for (img.fixups.items, 0..) |fix, f_idx| {
        _ = try mapRelocType(fix.kind);
        try sec_layouts[fix.section_index].relocs.append(allocator, f_idx);
    }

    for (sec_layouts) |*sl| {
        if (sl.relocs.items.len >= 0xffff) sl.characteristics |= 0x0100_0000; // IMAGE_SCN_LNK_NRELOC_OVFL
    }

    // Compute exact deterministic file offsets: COFF Header -> Section Headers -> Section Data -> Relocs -> Symtab -> Strtab.
    var cursor: u32 = COFF_FILE_HDR_SIZE + @as(u32, num_sections) * COFF_SEC_HDR_SIZE;
    for (img.sections.items, sec_layouts) |sec, *sl| {
        if (sec.kind != .bss and sl.size_of_raw_data > 0) {
            cursor = try alignUpU32(cursor, 4);
            sl.ptr_to_raw_data = cursor;
            cursor = std.math.add(u32, cursor, sl.size_of_raw_data) catch return error.OffsetOverflow;
        }
        if (sl.relocs.items.len > 0) {
            cursor = try alignUpU32(cursor, 4);
            sl.ptr_to_relocs = cursor;
            const rel_bytes = std.math.mul(u32, std.math.cast(u32, sl.relocs.items.len + @intFromBool(sl.relocs.items.len >= 0xffff)) orelse return error.OffsetOverflow, COFF_RELOC_SIZE) catch return error.OffsetOverflow;
            cursor = std.math.add(u32, cursor, rel_bytes) catch return error.OffsetOverflow;
        }
    }

    const num_symbols = std.math.cast(u32, img.symbols.items.len) orelse return error.OffsetOverflow;
    const ptr_to_symtab: u32 = if (num_symbols > 0) cursor else 0;

    // Build 4-byte-size-prefixed COFF string table while checking symbol names.
    var strtab: std.ArrayList(u8) = .empty;
    defer strtab.deinit(allocator);
    try strtab.appendNTimes(allocator, 0, 4);

    const sym_str_offs = try allocator.alloc(u32, img.symbols.items.len);
    defer allocator.free(sym_str_offs);
    for (img.symbols.items, 0..) |sym, i| {
        if (sym.name.len > 8) {
            sym_str_offs[i] = try appendStrtab(&strtab, allocator, sym.name);
        } else {
            sym_str_offs[i] = 0;
        }
    }
    const strtab_total = std.math.cast(u32, strtab.items.len) orelse return error.OffsetOverflow;
    std.mem.writeInt(u32, strtab.items[0..4], strtab_total, .little);

    var bw = image.ByteWriter.init(allocator, .little);
    errdefer bw.deinit();

    // 1. IMAGE_FILE_HEADER (20 bytes)
    try bw.writeU16(IMAGE_FILE_MACHINE_AMD64);
    try bw.writeU16(num_sections);
    try bw.writeU32(0); // TimeDateStamp (deterministic)
    try bw.writeU32(ptr_to_symtab);
    try bw.writeU32(num_symbols);
    try bw.writeU16(0); // SizeOfOptionalHeader
    try bw.writeU16(0); // Characteristics

    // 2. IMAGE_SECTION_HEADER array (40 bytes each)
    for (sec_layouts) |sl| {
        try bw.writeFixedStr(8, sl.coff_name);
        try bw.writeU32(0); // VirtualSize (must be 0 for .obj)
        try bw.writeU32(0); // VirtualAddress
        try bw.writeU32(sl.size_of_raw_data);
        try bw.writeU32(sl.ptr_to_raw_data);
        try bw.writeU32(sl.ptr_to_relocs);
        try bw.writeU32(0); // PointerToLinenumbers
        try bw.writeU16(@intCast(@min(sl.relocs.items.len, 0xffff)));
        try bw.writeU16(0); // NumberOfLinenumbers
        try bw.writeU32(sl.characteristics);
    }

    // 3. Section raw data (with in-place COFF addends) + relocations
    for (img.sections.items, sec_layouts) |sec, sl| {
        if (sec.kind != .bss and sl.size_of_raw_data > 0) {
            try bw.padTo(4);
            std.debug.assert((try bw.currentOffset()) == sl.ptr_to_raw_data);
            try bw.writeBytes(sec.bytes.items);

            // Apply Hadron fixup addends into COFF section raw bytes.
            const base: usize = sl.ptr_to_raw_data;
            for (sl.relocs.items) |f_idx| {
                const fix = img.fixups.items[f_idx];
                const pos = base + @as(usize, @intCast(fix.offset));
                switch (fix.kind) {
                    .abs64 => {
                        const existing = std.mem.readInt(i64, bw.bytes.items[pos..][0..8], .little);
                        const patched = std.math.add(i64, existing, fix.addend) catch return error.AddendOutOfRange;
                        std.mem.writeInt(i64, bw.bytes.items[pos..][0..8], patched, .little);
                    },
                    .x86_64_pc32, .x86_64_plt32, .pcrel32 => {
                        // COFF IMAGE_REL_AMD64_REL32 computes `S + disp - (P + 4)` while Hadron uses `S + addend - P`.
                        const existing: i64 = std.mem.readInt(i32, bw.bytes.items[pos..][0..4], .little);
                        const sum = std.math.add(i64, existing, fix.addend) catch return error.AddendOutOfRange;
                        const adj = std.math.add(i64, sum, 4) catch return error.AddendOutOfRange;
                        const patched = std.math.cast(i32, adj) orelse return error.AddendOutOfRange;
                        std.mem.writeInt(i32, bw.bytes.items[pos..][0..4], patched, .little);
                    },
                    .image_rel32 => {
                        const old = std.mem.readInt(u32, bw.bytes.items[pos..][0..4], .little);
                        const sum = std.math.add(i64, old, fix.addend) catch return error.AddendOutOfRange;
                        std.mem.writeInt(u32, bw.bytes.items[pos..][0..4], std.math.cast(u32, sum) orelse return error.AddendOutOfRange, .little);
                    },
                    .x86_64_secrel32, .section_index16 => if (fix.addend != 0) return error.AddendOutOfRange,
                    else => return error.UnsupportedRelocation,
                }
            }
        }
        if (sl.relocs.items.len > 0) {
            try bw.padTo(4);
            std.debug.assert((try bw.currentOffset()) == sl.ptr_to_relocs);
            if (sl.relocs.items.len >= 0xffff) {
                // Too many for the header: the first entry holds the number of entries, itself included.
                try bw.writeU32(@intCast(sl.relocs.items.len + 1));
                try bw.writeU32(0);
                try bw.writeU16(0);
            }
            for (sl.relocs.items) |f_idx| {
                const fix = img.fixups.items[f_idx];
                try bw.writeU32(@intCast(fix.offset));
                try bw.writeU32(fix.target_symbol);
                try bw.writeU16(try mapRelocType(fix.kind));
            }
        }
    }

    // 4. IMAGE_SYMBOL table (18 bytes per symbol)
    if (num_symbols > 0) {
        std.debug.assert((try bw.currentOffset()) == ptr_to_symtab);
        for (img.symbols.items, sym_str_offs) |sym, str_off| {
            if (sym.name.len <= 8) {
                try bw.writeFixedStr(8, sym.name);
            } else {
                try bw.writeU32(0);
                try bw.writeU32(str_off);
            }
            const value: u32 = std.math.cast(u32, sym.offset) orelse return error.OffsetOverflow;
            try bw.writeU32(value);
            const sec_num: i16 = if (sym.section_index) |sidx| blk: {
                const one_based = @as(u32, sidx) + 1;
                break :blk std.math.cast(i16, one_based) orelse return error.OffsetOverflow;
            } else IMAGE_SYM_UNDEFINED;
            try bw.writeU16(@bitCast(sec_num));
            const sym_type: u16 = if (sym.section_index) |sidx|
                if (img.sections.items[sidx].kind == .text) IMAGE_SYM_DTYPE_FUNCTION else IMAGE_SYM_TYPE_NULL
            else
                IMAGE_SYM_TYPE_NULL;
            try bw.writeU16(sym_type);
            const storage_class: u8 = switch (sym.binding) {
                .local => IMAGE_SYM_CLASS_STATIC,
                .global, .extern_undef => IMAGE_SYM_CLASS_EXTERNAL,
            };
            try bw.writeU8(storage_class);
            try bw.writeU8(0); // NumberOfAuxSymbols
        }
    }

    // 5. COFF String table
    try bw.writeBytes(strtab.items);

    return try bw.toOwnedSlice();
}

test "COFF x86-64 writer emits valid sections, long symbols, ADDR64/REL32, and passes /usr/bin/objdump" {
    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_windows);
    defer img.deinit();

    const s_text = try img.addSection(.text, ".text", 16);
    const s_ro = try img.addSection(.rodata, ".rdata", 8);
    const s_data = try img.addSection(.data, ".data", 8);
    const s_bss = try img.addSection(.bss, ".bss", 8);

    // 48 8d 05 00 00 00 00  (lea rax, [rip+0]) ; e8 00 00 00 00 (call rel32) ; c3 (ret)
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{
        0x48, 0x8d, 0x05, 0, 0, 0,    0,
        0xe8, 0,    0,    0, 0, 0xc3,
    });
    var val_ro: [8]u8 = undefined;
    std.mem.writeInt(u64, &val_ro, 77, .little);
    try img.sections.items[s_ro].bytes.appendSlice(std.testing.allocator, &val_ro);
    try img.sections.items[s_data].bytes.appendNTimes(std.testing.allocator, 0, 8);
    img.sections.items[s_bss].zero_fill_size = 16;

    const sym_loc = try img.addSymbol(.{
        .name = "local_ro_const_long_name",
        .binding = .local,
        .section_index = s_ro,
        .offset = 0,
        .size = 8,
    });
    const sym_fn = try img.addSymbol(.{
        .name = "entry_fn",
        .binding = .global,
        .section_index = s_text,
        .offset = 0,
        .size = 13,
    });
    const sym_bss = try img.addSymbol(.{
        .name = "bss_slot",
        .binding = .global,
        .section_index = s_bss,
        .offset = 0,
        .size = 16,
    });
    const sym_ptr = try img.addSymbol(.{
        .name = "fn_table_entry",
        .binding = .global,
        .section_index = s_data,
        .offset = 0,
        .size = 8,
    });
    _ = sym_ptr;
    const sym_ext = try img.addSymbol(.{
        .name = "external_win64_helper",
        .binding = .extern_undef,
    });

    try img.addFixup(.{ .section_index = s_text, .offset = 3, .kind = .x86_64_pc32, .target_symbol = sym_loc, .addend = -4 });
    try img.addFixup(.{ .section_index = s_text, .offset = 8, .kind = .x86_64_plt32, .target_symbol = sym_ext, .addend = -4 });
    try img.addFixup(.{ .section_index = s_data, .offset = 0, .kind = .abs64, .target_symbol = sym_fn, .addend = 0 });
    _ = sym_bss;

    const obj = try writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    try std.testing.expectEqual(@as(u16, IMAGE_FILE_MACHINE_AMD64), std.mem.readInt(u16, obj[0..2], .little));
    try std.testing.expectEqual(@as(u16, 4), std.mem.readInt(u16, obj[2..4], .little));

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "win_test.obj", .data = obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "win_test.obj" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "coff-x86-64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "IMAGE_REL_AMD64_REL32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "IMAGE_REL_AMD64_ADDR64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "local_ro_const_long_name") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "external_win64_helper") != null);
    }
}

test "COFF writer rejects non-COFF targets and unsupported relocations" {
    var img_elf = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_linux);
    defer img_elf.deinit();
    try std.testing.expectError(error.UnsupportedTarget, writeObject(std.testing.allocator, &img_elf));

    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_windows);
    defer img.deinit();
    const s_text = try img.addSection(.text, ".text", 16);
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{ 0, 0, 0, 0, 0, 0, 0, 0 });
    const sym_ext = try img.addSymbol(.{ .name = "ext_got", .binding = .extern_undef });
    try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .x86_64_gotpcrel, .target_symbol = sym_ext, .addend = -4 });
    try std.testing.expectError(error.UnsupportedRelocation, writeObject(std.testing.allocator, &img));
}

test "M06/R02c COFF: more relocations than the section header can count" {
    const alloc = std.testing.allocator;
    const n = 70_000;
    var img = image.EncodedImage.init(alloc, .x86_64_windows);
    defer img.deinit();
    const data = try img.addSection(.data, "data", 8);
    try img.sections.items[data].bytes.appendNTimes(alloc, 0, 8 * n);
    const sym = try img.addSymbol(.{ .name = "x", .binding = .extern_undef });
    for (0..n) |i| try img.addFixup(.{ .section_index = data, .offset = 8 * i, .kind = .abs64, .target_symbol = sym });
    const o = try writeObject(alloc, &img);
    defer alloc.free(o);
    const head = o[COFF_FILE_HDR_SIZE..][0..COFF_SEC_HDR_SIZE];
    try std.testing.expectEqual(@as(u16, 0xffff), std.mem.readInt(u16, head[32..34], .little));
    try std.testing.expect(std.mem.readInt(u32, head[36..40], .little) & 0x0100_0000 != 0);
    const relocs = std.mem.readInt(u32, head[24..28], .little);
    try std.testing.expectEqual(@as(u32, n + 1), std.mem.readInt(u32, o[relocs..][0..4], .little));
    const symtab = std.mem.readInt(u32, o[8..12], .little);
    try std.testing.expectEqual(relocs + 10 * (n + 1), symtab);
}
