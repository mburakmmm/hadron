const std = @import("std");
const builtin = @import("builtin");
const target_mod = @import("../target/target.zig");
const abi = @import("../targets/aarch64/abi.zig");
const encoder = @import("../targets/aarch64/encoder.zig");
const image = @import("image.zig");

pub const MachoError = error{
    UnsupportedTarget,
    InvalidImage,
    InvalidAlignment,
    FixupOutOfBounds,
    AddendOutOfRange,
    RelocationOverflow,
    OffsetOverflow,
    DuplicateSymbol,
    InvalidSymbol,
    StringTooLong,
    OutOfMemory,
};

// Mach-O 64-bit ARM64 constants (<mach-o/loader.h>, <mach-o/nlist.h>, <mach-o/arm64/reloc.h>).
const MH_MAGIC_64: u32 = 0xfeedfacf;
const CPU_TYPE_ARM64: u32 = 0x0100_000c;
const CPU_SUBTYPE_ARM64_ALL: u32 = 0;
const MH_OBJECT: u32 = 1;

const LC_SYMTAB: u32 = 0x2;
const LC_DYSYMTAB: u32 = 0xb;
const LC_SEGMENT_64: u32 = 0x19;
const LC_BUILD_VERSION: u32 = 0x32;

const PLATFORM_MACOS: u32 = 1;
const MINOS_MACOS_13_0: u32 = 0x000d_0000;

const S_REGULAR: u32 = 0x0;
const S_ZEROFILL: u32 = 0x1;
const S_ATTR_PURE_INSTRUCTIONS: u32 = 0x8000_0000;
const S_ATTR_SOME_INSTRUCTIONS: u32 = 0x0000_0400;

const N_EXT: u8 = 0x01;
const N_SECT: u8 = 0x0e;
const N_PEXT: u8 = 0x10;
const NO_SECT: u8 = 0;

const ARM64_RELOC_UNSIGNED: u4 = 0;
const ARM64_RELOC_BRANCH26: u4 = 2;
const ARM64_RELOC_PAGE21: u4 = 3;
const ARM64_RELOC_PAGEOFF12: u4 = 4;
const ARM64_RELOC_GOT_LOAD_PAGE21: u4 = 5;
const ARM64_RELOC_GOT_LOAD_PAGEOFF12: u4 = 6;
const ARM64_RELOC_TLVP_LOAD_PAGE21: u4 = 8;
const ARM64_RELOC_TLVP_LOAD_PAGEOFF12: u4 = 9;
const ARM64_RELOC_ADDEND: u4 = 10;

const MachoSectionInfo = struct {
    orig_index: u32,
    segname: []const u8,
    sectname: []const u8,
    flags: u32,
    addr: u64,
    size: u64,
    file_off: u32,
    align_log2: u32,
    reloff: u32,
    nreloc: u32,
};

const RelocEntry = struct {
    addr: u32,
    symbolnum: u24,
    pcrel: u1,
    length: u2,
    extern_bit: u1,
    reloc_type: u4,
};

const MappedSymbol = struct {
    strx: u32,
    n_type: u8,
    n_sect: u8,
    n_desc: u16,
    n_value: u64,
};

fn checkedAlignUpU64(val: u64, alignment: u32) MachoError!u64 {
    const a: u64 = @max(@as(u32, 1), alignment);
    const added = std.math.add(u64, val, a - 1) catch return error.OffsetOverflow;
    return added & ~(a - 1);
}

fn checkedAddU64(a: u64, b: u64) MachoError!u64 {
    return std.math.add(u64, a, b) catch return error.OffsetOverflow;
}

fn sectionMapping(sec: *const image.Section) struct { segname: []const u8, sectname: []const u8, flags: u32 } {
    return switch (sec.kind) {
        .text => .{
            .segname = "__TEXT",
            .sectname = if (std.mem.eql(u8, sec.name, "__text") or sec.name.len > 16) "__text" else sec.name,
            .flags = S_ATTR_PURE_INSTRUCTIONS | S_ATTR_SOME_INSTRUCTIONS,
        },
        .rodata => .{
            .segname = "__TEXT",
            .sectname = "__const",
            .flags = S_REGULAR,
        },
        .data => .{
            .segname = "__DATA",
            .sectname = "__data",
            .flags = S_REGULAR,
        },
        .bss => .{
            .segname = "__DATA",
            .sectname = "__bss",
            .flags = S_ZEROFILL,
        },
        .tdata => .{ .segname = "__DATA", .sectname = "__thread_data", .flags = 0x11 }, // S_THREAD_LOCAL_REGULAR
        .tbss => .{ .segname = "__DATA", .sectname = "__thread_bss", .flags = 0x12 }, // S_THREAD_LOCAL_ZEROFILL
        // Coalesced, no table of contents, no static symbols, live as long as what it describes.
        .eh_frame => .{ .segname = "__TEXT", .sectname = "__eh_frame", .flags = 0x6800_000b },
        // Lives as long as what it describes.
        .stack_map => .{ .segname = "__TEXT", .sectname = "__hadron_gcmap", .flags = 0x0800_0000 },
        .compact_unwind => .{ .segname = "__LD", .sectname = "__compact_unwind", .flags = 0x0200_0000 }, // S_ATTR_DEBUG
        .pdata, .xdata, .codeview => unreachable, // COFF only
        .debug_line => .{ .segname = "__DWARF", .sectname = "__debug_line", .flags = 0x0200_0000 },
        .debug_info => .{ .segname = "__DWARF", .sectname = "__debug_info", .flags = 0x0200_0000 },
        .debug_abbrev => .{ .segname = "__DWARF", .sectname = "__debug_abbrev", .flags = 0x0200_0000 },
        .tvars => .{ .segname = "__DATA", .sectname = "__thread_vars", .flags = 0x13 }, // S_THREAD_LOCAL_VARIABLES
    };
}

/// Serializes a validated `EncodedImage` directly into a 64-bit ARM64 Mach-O relocatable `.o` byte slice.
pub fn writeObject(allocator: std.mem.Allocator, img: *const image.EncodedImage) MachoError![]u8 {
    if (img.target.object_format != .macho or img.target.arch != .aarch64) {
        return error.UnsupportedTarget;
    }

    try img.validate();

    // Validate relocation kinds and addend ranges up front before any emission.
    for (img.fixups.items) |fix| {
        switch (fix.kind) {
            .aarch64_branch26, .aarch64_page21, .aarch64_pageoff12 => {
                if (fix.addend < -0x80_0000 or fix.addend > 0x7f_ffff) {
                    return error.AddendOutOfRange;
                }
            },
            .aarch64_got_load_page21, .aarch64_got_load_pageoff12, .aarch64_tlvp_page21, .aarch64_tlvp_pageoff12 => {
                if (fix.addend != 0) return error.AddendOutOfRange;
            },
            else => return error.RelocationOverflow,
            .abs64, .pcrel32, .pcrel64 => {},
        }
    }

    // 1. Order sections: non-zerofill sections first, S_ZEROFILL (.bss) sections last.
    const nsects: usize = img.sections.items.len;
    const orig_to_macho_sec = try allocator.alloc(u32, nsects);
    defer allocator.free(orig_to_macho_sec);

    var sec_infos = try allocator.alloc(MachoSectionInfo, nsects);
    defer allocator.free(sec_infos);

    var m_sec_idx: u32 = 0;
    for ([_]bool{ false, true }) |want_bss| {
        for (img.sections.items, 0..) |*sec, orig_idx| {
            if (sec.kind.isZeroFill() != want_bss) continue;
            const map = sectionMapping(sec);
            sec_infos[m_sec_idx] = .{
                .orig_index = @intCast(orig_idx),
                .segname = map.segname,
                .sectname = map.sectname,
                .flags = map.flags,
                .addr = 0,
                .size = sec.logicalSize(),
                .file_off = 0,
                .align_log2 = @ctz(sec.align_bytes),
                .reloff = 0,
                .nreloc = 0,
            };
            orig_to_macho_sec[orig_idx] = m_sec_idx;
            m_sec_idx += 1;
        }
    }

    // 2. Compute load commands size and initial data file offset (aligned to 8 bytes).
    const seg_cmd_size_u64: u64 = 72 + 80 * @as(u64, nsects);
    const seg_cmd_size = std.math.cast(u32, seg_cmd_size_u64) orelse return error.OffsetOverflow;
    const build_cmd_size: u32 = 24;
    const symtab_cmd_size: u32 = 24;
    const dysymtab_cmd_size: u32 = 80;
    const sizeofcmds = seg_cmd_size + build_cmd_size + symtab_cmd_size + dysymtab_cmd_size;
    const hdr_and_cmds_end: u64 = try checkedAddU64(32, sizeofcmds);
    const base_data_off = try checkedAlignUpU64(hdr_and_cmds_end, 8);

    // 3. Assign virtual addresses (`addr`), segment file offsets (`file_off`), `seg_filesize`, `seg_vmsize`.
    var vm_cursor: u64 = 0;
    var has_file_data = false;
    var non_bss_end_vm: u64 = 0;

    for (sec_infos) |*si| {
        const orig_sec = &img.sections.items[si.orig_index];
        vm_cursor = try checkedAlignUpU64(vm_cursor, orig_sec.align_bytes);
        si.addr = vm_cursor;
        if (!orig_sec.kind.isZeroFill()) {
            const foff = try checkedAddU64(base_data_off, vm_cursor);
            si.file_off = std.math.cast(u32, foff) orelse return error.OffsetOverflow;
            if (si.size > 0) has_file_data = true;
            vm_cursor = try checkedAddU64(vm_cursor, si.size);
            non_bss_end_vm = vm_cursor;
        } else {
            si.file_off = 0;
            vm_cursor = try checkedAddU64(vm_cursor, si.size);
        }
    }

    const seg_filesize: u64 = non_bss_end_vm;
    const seg_vmsize: u64 = vm_cursor;
    const seg_fileoff: u64 = if (has_file_data or seg_filesize > 0) base_data_off else 0;

    // 4. Sort symbols into Mach-O canonical buckets: local, defined global, extern_undef.
    // Distances are written as the difference of two symbols: these stand for the starts of the sections
    // that hold some.
    var starts: [2]u32 = undefined;
    var extra: u32 = 0;
    for (img.sections.items, 0..) |sec, i| if (sec.kind == .eh_frame or sec.kind == .stack_map) {
        if (extra == starts.len) return error.InvalidImage;
        starts[extra] = @intCast(i);
        extra += 1;
    };
    const nsyms: usize = img.symbols.items.len + extra;
    const orig_to_macho_sym = try allocator.alloc(u32, img.symbols.items.len);
    defer allocator.free(orig_to_macho_sym);

    var nlocalsym: u32 = extra;
    var nextdefsym: u32 = 0;
    var nundefsym: u32 = 0;
    for (img.symbols.items) |sym| {
        switch (sym.binding) {
            .local => nlocalsym += 1,
            .global => nextdefsym += 1,
            .extern_undef => nundefsym += 1,
        }
    }

    var mapped_syms = try allocator.alloc(MappedSymbol, nsyms);
    defer allocator.free(mapped_syms);
    var strtab: std.ArrayList(u8) = .empty;
    defer strtab.deinit(allocator);
    try strtab.append(allocator, 0); // index 0 is required empty NUL string

    var m_sym_idx: u32 = extra;
    for (starts[0..extra], mapped_syms[0..extra]) |s, *m| {
        // Without the leading `_` of all others; linkers drop names that start with `l`.
        m.* = .{ .strx = @intCast(strtab.items.len), .n_type = N_SECT, .n_sect = std.math.cast(u8, orig_to_macho_sec[s] + 1) orelse return error.OffsetOverflow, .n_desc = 0, .n_value = sec_infos[orig_to_macho_sec[s]].addr };
        try strtab.appendSlice(allocator, if (img.sections.items[s].kind == .eh_frame) "leh_frame\x00" else "lgcmap\x00");
    }
    for ([_]image.SymbolBinding{ .local, .global, .extern_undef }) |want_bind| {
        for (img.symbols.items, 0..) |sym, orig_idx| {
            if (sym.binding != want_bind) continue;
            const dec = try abi.formatSymbolName(allocator, img.target, sym.name);
            defer allocator.free(dec);

            const strx = std.math.cast(u32, strtab.items.len) orelse return error.OffsetOverflow;
            try strtab.appendSlice(allocator, dec);
            try strtab.append(allocator, 0);

            var n_type: u8 = switch (sym.binding) {
                .local => N_SECT,
                .global => N_SECT | N_EXT,
                .extern_undef => N_EXT,
            };
            if (sym.visibility == .hidden and sym.binding == .global) {
                n_type |= N_PEXT;
            }

            const n_sect: u8 = if (sym.section_index) |s_idx| blk: {
                const ms = orig_to_macho_sec[s_idx];
                break :blk std.math.cast(u8, ms + 1) orelse return error.OffsetOverflow;
            } else NO_SECT;

            const n_value: u64 = if (sym.section_index) |s_idx| blk: {
                const ms = orig_to_macho_sec[s_idx];
                break :blk try checkedAddU64(sec_infos[ms].addr, sym.offset);
            } else 0;

            mapped_syms[m_sym_idx] = .{
                .strx = strx,
                .n_type = n_type,
                .n_sect = n_sect,
                .n_desc = 0,
                .n_value = n_value,
            };
            orig_to_macho_sym[orig_idx] = m_sym_idx;
            m_sym_idx += 1;
        }
    }

    // Pad string table to 4-byte boundary.
    while (strtab.items.len % 4 != 0) try strtab.append(allocator, 0);

    // 5. Build per-section relocation lists (abs64 addends are patched into the written payloads).
    const sec_relocs = try allocator.alloc(std.ArrayList(RelocEntry), nsects);
    defer {
        for (sec_relocs) |*r| r.deinit(allocator);
        allocator.free(sec_relocs);
    }
    for (sec_relocs) |*r| r.* = .empty;

    const sorted_fixups = try allocator.dupe(image.Fixup, img.fixups.items);
    defer allocator.free(sorted_fixups);
    std.mem.sort(image.Fixup, sorted_fixups, {}, struct {
        fn less(_: void, a: image.Fixup, b: image.Fixup) bool {
            if (a.section_index != b.section_index) return a.section_index < b.section_index;
            if (a.offset != b.offset) return a.offset < b.offset;
            return a.target_symbol < b.target_symbol;
        }
    }.less);

    for (sorted_fixups) |fix| {
        const ms = orig_to_macho_sec[fix.section_index];
        const fix_addr = std.math.cast(u32, fix.offset) orelse return error.RelocationOverflow;
        const m_sym = orig_to_macho_sym[fix.target_symbol];
        const symnum24 = std.math.cast(u24, m_sym) orelse return error.RelocationOverflow;

        switch (fix.kind) {
            .abs64 => {
                // Debuggers read these objects without relocating them: debug sections hold the
                // address inside the object, and the relocation names a section (from 1 on).
                const debug = img.sections.items[fix.section_index].kind.isDebug();
                const sect = if (debug) img.symbols.items[fix.target_symbol].section_index orelse return error.InvalidSymbol else 0;
                try sec_relocs[ms].append(allocator, .{
                    .addr = fix_addr,
                    .symbolnum = if (debug) @intCast(orig_to_macho_sec[sect] + 1) else symnum24,
                    .pcrel = 0,
                    .length = 3,
                    .extern_bit = @intFromBool(!debug),
                    .reloc_type = ARM64_RELOC_UNSIGNED,
                });
            },
            .pcrel32, .pcrel64 => {
                const start = std.mem.findScalar(u32, starts[0..extra], fix.section_index) orelse return error.RelocationOverflow;
                const length: u2 = if (fix.kind == .pcrel32) 2 else 3;
                try sec_relocs[ms].append(allocator, .{ .addr = fix_addr, .symbolnum = @intCast(start), .pcrel = 0, .length = length, .extern_bit = 1, .reloc_type = 1 }); // ARM64_RELOC_SUBTRACTOR
                try sec_relocs[ms].append(allocator, .{ .addr = fix_addr, .symbolnum = symnum24, .pcrel = 0, .length = length, .extern_bit = 1, .reloc_type = ARM64_RELOC_UNSIGNED });
            },
            .aarch64_branch26, .aarch64_page21, .aarch64_pageoff12 => {
                if (fix.addend != 0) {
                    const add_i24: i24 = @intCast(fix.addend);
                    try sec_relocs[ms].append(allocator, .{
                        .addr = fix_addr,
                        .symbolnum = @bitCast(add_i24),
                        .pcrel = 0,
                        .length = 2,
                        .extern_bit = 0,
                        .reloc_type = ARM64_RELOC_ADDEND,
                    });
                }
                const is_pcrel: u1 = if (fix.kind == .aarch64_pageoff12) 0 else 1;
                const rtype: u4 = switch (fix.kind) {
                    .aarch64_branch26 => ARM64_RELOC_BRANCH26,
                    .aarch64_page21 => ARM64_RELOC_PAGE21,
                    .aarch64_pageoff12 => ARM64_RELOC_PAGEOFF12,
                    else => unreachable,
                };
                try sec_relocs[ms].append(allocator, .{
                    .addr = fix_addr,
                    .symbolnum = symnum24,
                    .pcrel = is_pcrel,
                    .length = 2,
                    .extern_bit = 1,
                    .reloc_type = rtype,
                });
            },
            .aarch64_got_load_page21, .aarch64_got_load_pageoff12, .aarch64_tlvp_page21, .aarch64_tlvp_pageoff12 => {
                const is_pcrel: u1 = if (fix.kind == .aarch64_got_load_page21 or fix.kind == .aarch64_tlvp_page21) 1 else 0;
                const rtype: u4 = switch (fix.kind) {
                    .aarch64_got_load_page21 => ARM64_RELOC_GOT_LOAD_PAGE21,
                    .aarch64_got_load_pageoff12 => ARM64_RELOC_GOT_LOAD_PAGEOFF12,
                    .aarch64_tlvp_page21 => ARM64_RELOC_TLVP_LOAD_PAGE21,
                    else => ARM64_RELOC_TLVP_LOAD_PAGEOFF12,
                };
                try sec_relocs[ms].append(allocator, .{
                    .addr = fix_addr,
                    .symbolnum = symnum24,
                    .pcrel = is_pcrel,
                    .length = 2,
                    .extern_bit = 1,
                    .reloc_type = rtype,
                });
            },
            else => return error.RelocationOverflow,
        }
    }

    // 6. Compute relocation offsets, symbol table offset, and string table offset.
    var file_cursor: u64 = try checkedAddU64(base_data_off, seg_filesize);
    for (0..nsects) |mi| {
        const cnt = std.math.cast(u32, sec_relocs[mi].items.len) orelse return error.RelocationOverflow;
        sec_infos[mi].nreloc = cnt;
        if (cnt > 0) {
            file_cursor = try checkedAlignUpU64(file_cursor, 4);
            sec_infos[mi].reloff = std.math.cast(u32, file_cursor) orelse return error.OffsetOverflow;
            file_cursor = try checkedAddU64(file_cursor, @as(u64, cnt) * 8);
        } else {
            sec_infos[mi].reloff = 0;
        }
    }

    const symoff_u64 = try checkedAlignUpU64(file_cursor, 8);
    const symoff = std.math.cast(u32, symoff_u64) orelse return error.OffsetOverflow;
    const stroff_u64 = try checkedAddU64(symoff_u64, @as(u64, nsyms) * 16);
    const stroff = std.math.cast(u32, stroff_u64) orelse return error.OffsetOverflow;
    const strsize = std.math.cast(u32, strtab.items.len) orelse return error.OffsetOverflow;
    const total_size = try checkedAddU64(stroff_u64, strsize);

    // 7. Write complete Mach-O object file using explicit little-endian ByteWriter.
    var bw = image.ByteWriter.init(allocator, .little);
    defer bw.deinit();
    try bw.bytes.ensureTotalCapacityPrecise(allocator, std.math.cast(usize, total_size) orelse return error.OffsetOverflow);

    // mach_header_64 (32 bytes)
    try bw.writeU32(MH_MAGIC_64);
    try bw.writeU32(CPU_TYPE_ARM64);
    try bw.writeU32(CPU_SUBTYPE_ARM64_ALL);
    try bw.writeU32(MH_OBJECT);
    try bw.writeU32(4); // LC_SEGMENT_64, LC_BUILD_VERSION, LC_SYMTAB, LC_DYSYMTAB
    try bw.writeU32(sizeofcmds);
    try bw.writeU32(0); // flags
    try bw.writeU32(0); // reserved

    // LC_SEGMENT_64 (72 bytes) + nsects * section_64 (80 bytes each)
    try bw.writeU32(LC_SEGMENT_64);
    try bw.writeU32(seg_cmd_size);
    try bw.writeFixedStr(16, "");
    try bw.writeU64(0); // vmaddr
    try bw.writeU64(seg_vmsize);
    try bw.writeU64(seg_fileoff);
    try bw.writeU64(seg_filesize);
    try bw.writeU32(7); // maxprot = rwx
    try bw.writeU32(7); // initprot = rwx
    try bw.writeU32(@intCast(nsects));
    try bw.writeU32(0); // flags

    for (sec_infos) |si| {
        try bw.writeFixedStr(16, si.sectname);
        try bw.writeFixedStr(16, si.segname);
        try bw.writeU64(si.addr);
        try bw.writeU64(si.size);
        try bw.writeU32(si.file_off);
        try bw.writeU32(si.align_log2);
        try bw.writeU32(si.reloff);
        try bw.writeU32(si.nreloc);
        try bw.writeU32(si.flags);
        try bw.writeU32(0); // reserved1
        try bw.writeU32(0); // reserved2
        try bw.writeU32(0); // reserved3
    }

    // LC_BUILD_VERSION (24 bytes)
    try bw.writeU32(LC_BUILD_VERSION);
    try bw.writeU32(build_cmd_size);
    try bw.writeU32(PLATFORM_MACOS);
    try bw.writeU32(MINOS_MACOS_13_0);
    try bw.writeU32(MINOS_MACOS_13_0);
    try bw.writeU32(0); // ntools

    // LC_SYMTAB (24 bytes)
    try bw.writeU32(LC_SYMTAB);
    try bw.writeU32(symtab_cmd_size);
    try bw.writeU32(symoff);
    try bw.writeU32(@intCast(nsyms));
    try bw.writeU32(if (nsyms > 0) stroff else 0);
    try bw.writeU32(if (nsyms > 0) strsize else 0);

    // LC_DYSYMTAB (80 bytes)
    try bw.writeU32(LC_DYSYMTAB);
    try bw.writeU32(dysymtab_cmd_size);
    try bw.writeU32(0); // ilocalsym
    try bw.writeU32(nlocalsym);
    try bw.writeU32(nlocalsym); // iextdefsym
    try bw.writeU32(nextdefsym);
    try bw.writeU32(nlocalsym + nextdefsym); // iundefsym
    try bw.writeU32(nundefsym);
    try bw.writeZeros(12 * 4);

    // Pad to base_data_off and emit initialized section payloads.
    try bw.padTo(8);
    for (0..nsects) |mi| {
        const si = sec_infos[mi];
        const orig_sec = &img.sections.items[si.orig_index];
        if (orig_sec.kind.isZeroFill()) continue;
        const cur = bw.bytes.items.len;
        if (si.file_off > cur) {
            try bw.writeZeros(si.file_off - cur);
        }
        try bw.writeBytes(orig_sec.bytes.items);
    }
    for (sorted_fixups) |fix| {
        if (fix.kind != .abs64 and fix.kind != .pcrel32 and fix.kind != .pcrel64) continue;
        const sym = img.symbols.items[fix.target_symbol];
        const value = if (fix.kind == .abs64 and img.sections.items[fix.section_index].kind.isDebug())
            fix.addend + @as(i64, @intCast(sec_infos[orig_to_macho_sec[sym.section_index.?]].addr + sym.offset))
        else if (fix.kind == .abs64) fix.addend else fix.addend - @as(i64, @intCast(fix.offset));
        const payload = bw.bytes.items[sec_infos[orig_to_macho_sec[fix.section_index]].file_off..][0..img.sections.items[fix.section_index].bytes.items.len];
        if (fix.kind == .pcrel32) {
            std.mem.writeInt(i32, payload[@intCast(fix.offset)..][0..4], std.math.cast(i32, value) orelse return error.AddendOutOfRange, .little);
        } else std.mem.writeInt(u64, payload[@intCast(fix.offset)..][0..8], @bitCast(value), .little);
    }
    const target_end_of_data = base_data_off + seg_filesize;
    if (bw.bytes.items.len < target_end_of_data) {
        try bw.writeZeros(@intCast(target_end_of_data - bw.bytes.items.len));
    }

    // Emit per-section relocation tables.
    for (0..nsects) |mi| {
        if (sec_relocs[mi].items.len == 0) continue;
        try bw.padTo(4);
        for (sec_relocs[mi].items) |r| {
            try bw.writeU32(r.addr);
            const word1: u32 = @as(u32, r.symbolnum) |
                (@as(u32, r.pcrel) << 24) |
                (@as(u32, r.length) << 25) |
                (@as(u32, r.extern_bit) << 27) |
                (@as(u32, r.reloc_type) << 28);
            try bw.writeU32(word1);
        }
    }

    // Emit nlist_64 symbol table (16 bytes per symbol).
    try bw.padTo(8);
    for (mapped_syms) |msym| {
        try bw.writeU32(msym.strx);
        try bw.writeU8(msym.n_type);
        try bw.writeU8(msym.n_sect);
        try bw.writeU16(msym.n_desc);
        try bw.writeU64(msym.n_value);
    }

    // Emit string table when symbols are present.
    if (nsyms > 0) {
        try bw.writeBytes(strtab.items);
    }

    return bw.toOwnedSlice();
}

test "Mach-O writer layout, S_ZEROFILL offset==0, relocations, and negative checks" {
    // 1. Structural verification + ARM64_RELOC_ADDEND + abs64 + S_ZEROFILL.
    {
        var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_macos);
        defer img.deinit();

        const s_bss = try img.addSection(.bss, "__bss", 8);
        img.sections.items[s_bss].zero_fill_size = 8;
        const s_text = try img.addSection(.text, "__text", 4);
        try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{ 0x00, 0x00, 0x00, 0x94 }); // bl 0
        const s_data = try img.addSection(.data, "__data", 8);
        try img.sections.items[s_data].bytes.appendNTimes(std.testing.allocator, 0, 8);

        const sym_local = try img.addSymbol(.{ .name = "Ltmp", .binding = .local, .section_index = s_bss, .offset = 0 });
        const sym_global = try img.addSymbol(.{ .name = "fn_entry", .binding = .global, .section_index = s_text, .offset = 0 });
        const sym_ext = try img.addSymbol(.{ .name = "ext_target", .binding = .extern_undef });

        try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .aarch64_branch26, .target_symbol = sym_ext, .addend = -4 });
        try img.addFixup(.{ .section_index = s_data, .offset = 0, .kind = .abs64, .target_symbol = sym_local, .addend = 8 });
        _ = sym_global;

        const obj = try writeObject(std.testing.allocator, &img);
        defer std.testing.allocator.free(obj);

        try std.testing.expectEqual(MH_MAGIC_64, std.mem.readInt(u32, obj[0..4], .little));
        try std.testing.expectEqual(CPU_TYPE_ARM64, std.mem.readInt(u32, obj[4..8], .little));
        try std.testing.expectEqual(MH_OBJECT, std.mem.readInt(u32, obj[12..16], .little));
        // Notice section ordering put __bss last and gave it file offset == 0 (S_ZEROFILL).
        // section_64 entries start at offset 32 (header) + 72 (LC_SEGMENT_64 header) = 104, stride 80.
        const sec2_off = 104 + 2 * 80;
        const bss_file_off = std.mem.readInt(u32, obj[sec2_off + 48 ..][0..4], .little);
        const bss_flags = std.mem.readInt(u32, obj[sec2_off + 64 ..][0..4], .little);
        try std.testing.expectEqual(@as(u32, 0), bss_file_off);
        try std.testing.expectEqual(S_ZEROFILL, bss_flags);
        // __text has 2 relocations (ADDEND + BRANCH26).
        const text_nreloc = std.mem.readInt(u32, obj[104 + 60 ..][0..4], .little);
        try std.testing.expectEqual(@as(u32, 2), text_nreloc);
        // The abs64 addend lands in the __data payload, not in the image's own bytes.
        const data_off = std.mem.readInt(u32, obj[104 + 80 + 48 ..][0..4], .little);
        try std.testing.expectEqual(@as(u64, 8), std.mem.readInt(u64, obj[data_off..][0..8], .little));
        try std.testing.expectEqual(@as(u64, 0), std.mem.readInt(u64, img.sections.items[s_data].bytes.items[0..8], .little));
    }

    // 2. Negative checks: UnsupportedTarget, AddendOutOfRange, FixupOutOfBounds.
    {
        var img_bad_target = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_linux);
        defer img_bad_target.deinit();
        try std.testing.expectError(error.UnsupportedTarget, writeObject(std.testing.allocator, &img_bad_target));

        var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_macos);
        defer img.deinit();
        const s_text = try img.addSection(.text, "__text", 4);
        try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{ 0x00, 0x00, 0x00, 0x94 });
        const sym = try img.addSymbol(.{ .name = "ext", .binding = .extern_undef });

        try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .aarch64_branch26, .target_symbol = sym, .addend = 0x80_0000 });
        try std.testing.expectError(error.AddendOutOfRange, writeObject(std.testing.allocator, &img));
        _ = img.fixups.pop();

        try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .aarch64_got_load_page21, .target_symbol = sym, .addend = 4 });
        try std.testing.expectError(error.AddendOutOfRange, writeObject(std.testing.allocator, &img));
        _ = img.fixups.pop();

        try img.addFixup(.{ .section_index = s_text, .offset = 2, .kind = .aarch64_branch26, .target_symbol = sym });
        try std.testing.expectError(error.FixupOutOfBounds, writeObject(std.testing.allocator, &img));
    }
}

test "Mach-O ARM64 otool/nm inspection and cc link+execute on Apple Silicon" {
    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return;

    var cb = encoder.CodeBuffer.init(std.testing.allocator);
    defer cb.deinit();

    // hadron_compute(x0, x1):
    //   sp -= 32; stp x29, x30, [sp, #16]; add x29, sp, #16; stp x19, x20, [sp, #0]
    //   mov x19, x0; mov x20, x1
    //   bl _c_double
    //   adrp x9, _g_data_val; add x9, x9, #0; ldr x10, [x9, #0]
    //   add x0, x0, x10; add x0, x0, x20
    //   adrp x11, _g_bss_out; add x11, x11, #0; str x0, [x11, #0]
    //   adrp x12, _ro_pair+8; add x12, x12, #0; ldr x13, [x12, #0]
    //   add x0, x0, x13
    //   ldp x19, x20, [sp, #0]; ldp x29, x30, [sp, #16]; add sp, sp, #32; ret
    _ = try cb.emit(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 32, false));
    _ = try cb.emit(try encoder.stpOff(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, 16));
    _ = try cb.emit(try encoder.addImm(.x64, abi.PReg.fp_reg, abi.PReg.sp, 16, false));
    _ = try cb.emit(try encoder.stpOff(abi.PReg.gpr(19), abi.PReg.gpr(20), abi.PReg.sp, 0));
    _ = try cb.emit(try encoder.movReg(.x64, abi.PReg.gpr(19), abi.PReg.gpr(0)));
    _ = try cb.emit(try encoder.movReg(.x64, abi.PReg.gpr(20), abi.PReg.gpr(1)));

    const off_bl = try cb.emit(try encoder.bl(0));

    const off_data_page = try cb.emit(try encoder.adrp(abi.PReg.gpr(9), 0));
    const off_data_pageoff = try cb.emit(try encoder.addPageOff(abi.PReg.gpr(9), abi.PReg.gpr(9), 0));
    _ = try cb.emit(try encoder.ldrUOff(.x64, abi.PReg.gpr(10), abi.PReg.gpr(9), 0));
    _ = try cb.emit(try encoder.addReg(.x64, abi.PReg.gpr(0), abi.PReg.gpr(0), abi.PReg.gpr(10)));
    _ = try cb.emit(try encoder.addReg(.x64, abi.PReg.gpr(0), abi.PReg.gpr(0), abi.PReg.gpr(20)));

    const off_bss_page = try cb.emit(try encoder.adrp(abi.PReg.gpr(11), 0));
    const off_bss_pageoff = try cb.emit(try encoder.addPageOff(abi.PReg.gpr(11), abi.PReg.gpr(11), 0));
    _ = try cb.emit(try encoder.strUOff(.x64, abi.PReg.gpr(0), abi.PReg.gpr(11), 0));

    const off_ro_page = try cb.emit(try encoder.adrp(abi.PReg.gpr(12), 0));
    const off_ro_pageoff = try cb.emit(try encoder.addPageOff(abi.PReg.gpr(12), abi.PReg.gpr(12), 0));
    _ = try cb.emit(try encoder.ldrUOff(.x64, abi.PReg.gpr(13), abi.PReg.gpr(12), 0));
    _ = try cb.emit(try encoder.addReg(.x64, abi.PReg.gpr(0), abi.PReg.gpr(0), abi.PReg.gpr(13)));

    _ = try cb.emit(try encoder.ldpOff(abi.PReg.gpr(19), abi.PReg.gpr(20), abi.PReg.sp, 0));
    _ = try cb.emit(try encoder.ldpOff(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, 16));
    _ = try cb.emit(try encoder.addImm(.x64, abi.PReg.sp, abi.PReg.sp, 32, false));
    _ = try cb.emit(try encoder.ret(abi.PReg.lr_reg));

    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_macos);
    defer img.deinit();

    const s_text = try img.addSection(.text, "__text", 4);
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, cb.bytes.items);

    const s_ro = try img.addSection(.rodata, "__const", 8);
    var ro_bytes: [16]u8 = undefined;
    std.mem.writeInt(u64, ro_bytes[0..8], 7, .little);
    std.mem.writeInt(u64, ro_bytes[8..16], 35, .little);
    try img.sections.items[s_ro].bytes.appendSlice(std.testing.allocator, &ro_bytes);

    const s_data = try img.addSection(.data, "__data", 8);
    var data_bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &data_bytes, 100, .little);
    try img.sections.items[s_data].bytes.appendSlice(std.testing.allocator, &data_bytes);

    const s_bss = try img.addSection(.bss, "__bss", 8);
    img.sections.items[s_bss].zero_fill_size = 8;

    const sym_fn = try img.addSymbol(.{ .name = "hadron_compute", .binding = .global, .section_index = s_text, .offset = 0 });
    const sym_ro = try img.addSymbol(.{ .name = "ro_pair", .binding = .local, .section_index = s_ro, .offset = 0 });
    const sym_data = try img.addSymbol(.{ .name = "g_data_val", .binding = .local, .section_index = s_data, .offset = 0 });
    const sym_bss = try img.addSymbol(.{ .name = "g_bss_out", .binding = .global, .section_index = s_bss, .offset = 0 });
    const sym_ext = try img.addSymbol(.{ .name = "c_double", .binding = .extern_undef });
    _ = sym_fn;

    try img.addFixup(.{ .section_index = s_text, .offset = off_bl, .kind = .aarch64_branch26, .target_symbol = sym_ext });
    try img.addFixup(.{ .section_index = s_text, .offset = off_data_page, .kind = .aarch64_page21, .target_symbol = sym_data });
    try img.addFixup(.{ .section_index = s_text, .offset = off_data_pageoff, .kind = .aarch64_pageoff12, .target_symbol = sym_data });
    try img.addFixup(.{ .section_index = s_text, .offset = off_bss_page, .kind = .aarch64_page21, .target_symbol = sym_bss });
    try img.addFixup(.{ .section_index = s_text, .offset = off_bss_pageoff, .kind = .aarch64_pageoff12, .target_symbol = sym_bss });
    try img.addFixup(.{ .section_index = s_text, .offset = off_ro_page, .kind = .aarch64_page21, .target_symbol = sym_ro, .addend = 8 });
    try img.addFixup(.{ .section_index = s_text, .offset = off_ro_pageoff, .kind = .aarch64_pageoff12, .target_symbol = sym_ro, .addend = 8 });

    const obj = try writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "hadron_test.o", .data = obj });
    try tmp.dir.writeFile(std.testing.io, .{
        .sub_path = "main.c",
        .data =
        \\#include <stdint.h>
        \\extern int64_t hadron_compute(int64_t a, int64_t b);
        \\extern int64_t g_bss_out;
        \\int64_t c_double(int64_t v) { return v * 2; }
        \\int main(void) {
        \\    int64_t r = hadron_compute(10, 5);
        \\    if (r != 160 || g_bss_out != 125) return 1;
        \\    return 0;
        \\}
        ,
    });

    const otool_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{ "/usr/bin/otool", "-hv", "-l", "-r", "hadron_test.o" },
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(otool_res.stdout);
    defer std.testing.allocator.free(otool_res.stderr);
    try std.testing.expect(otool_res.term == .exited and otool_res.term.exited == 0);
    try std.testing.expect(std.mem.indexOf(u8, otool_res.stdout, "ADDEND") != null);
    try std.testing.expect(std.mem.indexOf(u8, otool_res.stdout, "PAGE21") != null);

    const nm_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{ "/usr/bin/nm", "hadron_test.o" },
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(nm_res.stdout);
    defer std.testing.allocator.free(nm_res.stderr);
    try std.testing.expect(nm_res.term == .exited and nm_res.term.exited == 0);
    try std.testing.expect(std.mem.indexOf(u8, nm_res.stdout, "_hadron_compute") != null);
    try std.testing.expect(std.mem.indexOf(u8, nm_res.stdout, "_g_bss_out") != null);

    const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{ "/usr/bin/cc", "main.c", "hadron_test.o", "-o", "hadron_bin" },
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(cc_res.stdout);
    defer std.testing.allocator.free(cc_res.stderr);
    try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

    const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{"./hadron_bin"},
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(run_res.stdout);
    defer std.testing.allocator.free(run_res.stderr);
    try std.testing.expect(run_res.term == .exited and run_res.term.exited == 0);
}
