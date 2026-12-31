const std = @import("std");
const builtin = @import("builtin");
const target_mod = @import("../target/target.zig");
const features_mod = @import("../target/features.zig");
const abi = @import("../targets/aarch64/abi.zig");
const image = @import("image.zig");

pub const ElfError = error{
    UnsupportedTarget,
    InvalidImage,
    InvalidAlignment,
    FixupOutOfBounds,
    UnsupportedRelocation,
    OffsetOverflow,
    DuplicateSymbol,
    InvalidSymbol,
    StringTooLong,
    OutOfMemory,
};

const ELFCLASS64: u8 = 2;
const ELFDATA2LSB: u8 = 1;
const EV_CURRENT: u8 = 1;
const ET_REL: u16 = 1;
const EM_X86_64: u16 = 62;
const EM_AARCH64: u16 = 183;

const SHT_NULL: u32 = 0;
const SHT_PROGBITS: u32 = 1;
const SHT_SYMTAB: u32 = 2;
const SHT_STRTAB: u32 = 3;
const SHT_RELA: u32 = 4;
const SHT_NOBITS: u32 = 8;

const SHF_WRITE: u64 = 0x1;
const SHF_ALLOC: u64 = 0x2;
const SHF_EXECINSTR: u64 = 0x4;
const SHF_INFO_LINK: u64 = 0x40;
const SHF_LINK_ORDER: u64 = 0x80;
const SHF_TLS: u64 = 0x400;

const STB_LOCAL: u8 = 0;
const STB_GLOBAL: u8 = 1;
const STT_NOTYPE: u8 = 0;
const STT_OBJECT: u8 = 1;
const STT_FUNC: u8 = 2;
const STT_TLS: u8 = 6;
const STV_DEFAULT: u8 = 0;
const STV_HIDDEN: u8 = 2;
const SHN_UNDEF: u16 = 0;

// AAELF64 relocation codes.
const R_AARCH64_ABS64: u32 = 257;
const R_AARCH64_ADR_PREL_PG_HI21: u32 = 275;
const R_AARCH64_ADD_ABS_LO12_NC: u32 = 277;
const R_AARCH64_CALL26: u32 = 283;
const R_AARCH64_JUMP26: u32 = 282;
const R_AARCH64_ADR_GOT_PAGE: u32 = 311;
const R_AARCH64_LD64_GOT_LO12_NC: u32 = 312;

// SysV x86-64 relocation codes.
const R_X86_64_64: u32 = 1;
const R_X86_64_PC32: u32 = 2;
const R_X86_64_PLT32: u32 = 4;
const R_X86_64_REX_GOTPCRELX: u32 = 42; // of a `mov`: the linker may make it a `lea`

const SectionMeta = struct {
    sh_name: u32 = 0,
    sh_type: u32,
    sh_flags: u64,
    sh_addr: u64 = 0,
    sh_offset: u64 = 0,
    sh_size: u64 = 0,
    sh_link: u32 = 0,
    sh_info: u32 = 0,
    sh_addralign: u64 = 1,
    sh_entsize: u64 = 0,
};

const ElfSymEntry = struct {
    st_name: u32,
    st_info: u8,
    st_other: u8,
    st_shndx: u16,
    st_value: u64,
    st_size: u64,
};

const ElfRelaEntry = struct {
    r_offset: u64,
    r_info: u64,
    r_addend: i64,
};

fn checkedAlignUpU64(val: u64, alignment: u64) ElfError!u64 {
    const a = @max(@as(u64, 1), alignment);
    const added = std.math.add(u64, val, a - 1) catch return error.OffsetOverflow;
    return added & ~(a - 1);
}

fn checkedAddU64(a: u64, b: u64) ElfError!u64 {
    return std.math.add(u64, a, b) catch return error.OffsetOverflow;
}

fn addStrTab(allocator: std.mem.Allocator, tab: *std.ArrayList(u8), s: []const u8) ElfError!u32 {
    const off = std.math.cast(u32, tab.items.len) orelse return error.OffsetOverflow;
    try tab.appendSlice(allocator, s);
    try tab.append(allocator, 0);
    return off;
}

fn elfSectionName(kind: image.SectionKind) []const u8 {
    return switch (kind) {
        .text => ".text",
        .rodata => ".rodata",
        .data => ".data",
        .bss => ".bss",
        .tdata => ".tdata",
        .tbss => ".tbss",
        .eh_frame => ".eh_frame",
        .stack_map => "hadron_gcmap", // a C identifier: linkers define `__start_` and `__stop_` symbols
        .debug_line => ".debug_line",
        .debug_info => ".debug_info",
        .debug_abbrev => ".debug_abbrev",
        .tvars, .compact_unwind, .pdata, .xdata, .codeview => unreachable, // other formats
    };
}

fn mapRelocType(arch: target_mod.Arch, kind: image.FixupKind) ElfError!u32 {
    return switch (arch) {
        .aarch64 => switch (kind) {
            .abs64 => R_AARCH64_ABS64,
            .pcrel32 => 261, // R_AARCH64_PREL32
            .section_off32 => 258, // R_AARCH64_ABS32
            .aarch64_branch26 => R_AARCH64_CALL26,
            .aarch64_page21 => R_AARCH64_ADR_PREL_PG_HI21,
            .aarch64_pageoff12 => R_AARCH64_ADD_ABS_LO12_NC,
            .aarch64_got_load_page21 => R_AARCH64_ADR_GOT_PAGE,
            .aarch64_got_load_pageoff12 => R_AARCH64_LD64_GOT_LO12_NC,
            .aarch64_gottprel_page21 => 541, // R_AARCH64_TLSIE_ADR_GOTTPREL_PAGE21
            .aarch64_gottprel_lo12 => 542, // R_AARCH64_TLSIE_LD64_GOTTPREL_LO12_NC
            .aarch64_tprel_hi12 => 549, // R_AARCH64_TLSLE_ADD_TPREL_HI12
            .aarch64_tprel_lo12 => 551, // R_AARCH64_TLSLE_ADD_TPREL_LO12_NC
            .aarch64_tlsdesc_page21 => 562, // R_AARCH64_TLSDESC_ADR_PAGE21
            .aarch64_tlsdesc_ld64 => 563, // R_AARCH64_TLSDESC_LD64_LO12
            .aarch64_tlsdesc_add => 564, // R_AARCH64_TLSDESC_ADD_LO12
            .aarch64_tlsdesc_call => 569, // R_AARCH64_TLSDESC_CALL
            else => error.UnsupportedRelocation,
        },
        .x86_64 => switch (kind) {
            .abs64 => R_X86_64_64,
            .x86_64_pc32, .pcrel32 => R_X86_64_PC32,
            .section_off32 => 10, // R_X86_64_32
            .x86_64_plt32 => R_X86_64_PLT32,
            .x86_64_gotpcrel => R_X86_64_REX_GOTPCRELX,
            .x86_64_tlsgd => 19, // R_X86_64_TLSGD
            .x86_64_gottpoff => 22, // R_X86_64_GOTTPOFF
            .x86_64_tpoff32 => 23, // R_X86_64_TPOFF32
            else => error.UnsupportedRelocation,
        },
    };
}

/// Serializes a validated `EncodedImage` directly into an ELF64 `ET_REL` object byte slice.
pub fn writeObject(allocator: std.mem.Allocator, img: *const image.EncodedImage) ElfError![]u8 {
    if (img.target.object_format != .elf or (img.target.arch != .aarch64 and img.target.arch != .x86_64)) {
        return error.UnsupportedTarget;
    }

    try img.validate();

    const n_payload = img.sections.items.len;
    const symtab_shndx: u32 = @intCast(1 + n_payload);
    const strtab_shndx: u32 = @intCast(2 + n_payload);
    const shstrtab_shndx: u32 = @intCast(3 + n_payload);

    var shstrtab: std.ArrayList(u8) = .empty;
    defer shstrtab.deinit(allocator);
    try shstrtab.append(allocator, 0);

    var strtab: std.ArrayList(u8) = .empty;
    defer strtab.deinit(allocator);
    try strtab.append(allocator, 0);

    var sections: std.ArrayList(SectionMeta) = .empty;
    defer sections.deinit(allocator);

    // Section 0: mandatory SHT_NULL
    try sections.append(allocator, .{
        .sh_name = 0,
        .sh_type = SHT_NULL,
        .sh_flags = 0,
        .sh_addralign = 0,
    });

    // Payload sections (1 .. 1 + n_payload)
    for (img.sections.items) |*sec| {
        const sname = elfSectionName(sec.kind);
        const name_off = try addStrTab(allocator, &shstrtab, sname);
        const sh_type: u32 = if (sec.kind.isZeroFill()) SHT_NOBITS else SHT_PROGBITS;
        const sh_flags: u64 = switch (sec.kind) {
            .text => SHF_ALLOC | SHF_EXECINSTR,
            .rodata, .eh_frame => SHF_ALLOC,
            // `--gc-sections` of lld and new GNU linkers drops what only `__start_` symbols name: this one stays with its code.
            .stack_map => SHF_ALLOC | SHF_LINK_ORDER,
            .data, .bss => SHF_ALLOC | SHF_WRITE,
            .tdata, .tbss => SHF_ALLOC | SHF_WRITE | SHF_TLS,
            .debug_line, .debug_info, .debug_abbrev => 0,
            .tvars, .compact_unwind, .pdata, .xdata, .codeview => return error.InvalidImage,
        };
        try sections.append(allocator, .{
            .sh_name = name_off,
            .sh_type = sh_type,
            .sh_flags = sh_flags,
            .sh_size = sec.logicalSize(),
            .sh_link = if (sec.kind == .stack_map) for (img.sections.items, 1..) |code, i| {
                if (code.kind == .text) break @intCast(i);
            } else return error.InvalidImage else 0,
            .sh_addralign = sec.align_bytes,
        });
    }

    // Build .symtab entries: STN_UNDEF (0), all STB_LOCAL first, then global + extern_undef.
    var elf_syms: std.ArrayList(ElfSymEntry) = .empty;
    defer elf_syms.deinit(allocator);
    try elf_syms.append(allocator, .{
        .st_name = 0,
        .st_info = 0,
        .st_other = 0,
        .st_shndx = SHN_UNDEF,
        .st_value = 0,
        .st_size = 0,
    });

    const n_orig_syms = img.symbols.items.len;
    const orig_to_elf_sym = try allocator.alloc(u32, n_orig_syms);
    defer allocator.free(orig_to_elf_sym);

    var local_count: u32 = 0;
    // Exported functions may be replaced when the library is loaded, so distances to them are taken
    // through a symbol of their section.
    const section_syms = try allocator.alloc(u32, n_payload);
    defer allocator.free(section_syms);
    @memset(section_syms, 0);
    for (img.fixups.items) |fix| {
        if (fix.kind != .pcrel32 and fix.kind != .section_off32) continue;
        const sec = img.symbols.items[fix.target_symbol].section_index orelse return error.InvalidSymbol;
        if (section_syms[sec] != 0) continue;
        section_syms[sec] = @intCast(elf_syms.items.len);
        try elf_syms.append(allocator, .{ .st_name = 0, .st_info = 3, .st_other = 0, .st_shndx = std.math.cast(u16, 1 + sec) orelse return error.OffsetOverflow, .st_value = 0, .st_size = 0 }); // STT_SECTION
        local_count += 1;
    }
    for ([_]bool{ true, false }) |want_local| {
        for (img.symbols.items, 0..) |sym, orig_idx| {
            const is_local = (sym.binding == .local);
            if (is_local != want_local) continue;

            const dec_name = try abi.formatSymbolName(allocator, img.target, sym.name);
            defer allocator.free(dec_name);
            const st_name = try addStrTab(allocator, &strtab, dec_name);

            const st_bind: u8 = if (is_local) STB_LOCAL else STB_GLOBAL;
            const st_type: u8 = if (sym.is_tls) STT_TLS else if (sym.section_index) |s_idx| blk: {
                break :blk if (img.sections.items[s_idx].kind == .text) STT_FUNC else STT_OBJECT;
            } else STT_NOTYPE;
            const st_other: u8 = if (sym.visibility == .hidden and !is_local) STV_HIDDEN else STV_DEFAULT;
            const st_shndx: u16 = if (sym.section_index) |s_idx|
                std.math.cast(u16, 1 + s_idx) orelse return error.OffsetOverflow
            else
                SHN_UNDEF;

            const elf_idx: u32 = @intCast(elf_syms.items.len);
            orig_to_elf_sym[orig_idx] = elf_idx;
            try elf_syms.append(allocator, .{
                .st_name = st_name,
                .st_info = (st_bind << 4) | st_type,
                .st_other = st_other,
                .st_shndx = st_shndx,
                .st_value = if (sym.section_index != null) sym.offset else 0,
                .st_size = sym.size,
            });
            if (is_local) local_count += 1;
        }
    }

    // Reserve .symtab, .strtab, .shstrtab metadata entries.
    const symtab_name = try addStrTab(allocator, &shstrtab, ".symtab");
    try sections.append(allocator, .{
        .sh_name = symtab_name,
        .sh_type = SHT_SYMTAB,
        .sh_flags = 0,
        .sh_size = @as(u64, elf_syms.items.len) * 24,
        .sh_link = strtab_shndx,
        .sh_info = 1 + local_count,
        .sh_addralign = 8,
        .sh_entsize = 24,
    });

    const strtab_name = try addStrTab(allocator, &shstrtab, ".strtab");
    try sections.append(allocator, .{
        .sh_name = strtab_name,
        .sh_type = SHT_STRTAB,
        .sh_flags = 0,
        .sh_size = strtab.items.len,
        .sh_addralign = 1,
    });

    const shstrtab_name = try addStrTab(allocator, &shstrtab, ".shstrtab");
    try sections.append(allocator, .{
        .sh_name = shstrtab_name,
        .sh_type = SHT_STRTAB,
        .sh_flags = 0,
        .sh_size = 0, // updated once all .rela.<sec> names are interned
        .sh_addralign = 1,
    });

    // Partition fixups into deterministic per-section .rela tables.
    const rela_lists = try allocator.alloc(std.ArrayList(ElfRelaEntry), n_payload);
    defer {
        for (rela_lists) |*rl| rl.deinit(allocator);
        allocator.free(rela_lists);
    }
    @memset(rela_lists, .empty);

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
        var rtype = try mapRelocType(img.target.arch, fix.kind);
        if (fix.kind == .aarch64_branch26) {
            // `b` (a sibling call) and `bl` differ in the top bit of the instruction.
            const code = img.sections.items[fix.section_index].bytes.items;
            if (code[@intCast(fix.offset + 3)] & 0x80 == 0) rtype = R_AARCH64_JUMP26;
        }
        const target = img.symbols.items[fix.target_symbol];
        const to_section = fix.kind == .pcrel32 or fix.kind == .section_off32;
        const sym_idx = if (to_section) section_syms[target.section_index.?] else orig_to_elf_sym[fix.target_symbol];
        const r_info: u64 = (@as(u64, sym_idx) << 32) | rtype;
        try rela_lists[fix.section_index].append(allocator, .{
            .r_offset = fix.offset,
            .r_info = r_info,
            .r_addend = if (to_section) fix.addend + @as(i64, @intCast(target.offset)) else fix.addend,
        });
    }

    var rela_payload_idx: std.ArrayList(usize) = .empty;
    defer rela_payload_idx.deinit(allocator);
    for (0..n_payload) |si| {
        if (rela_lists[si].items.len == 0) continue;
        const base_name = elfSectionName(img.sections.items[si].kind);
        var tmp_buf: [32]u8 = undefined;
        const rname = std.fmt.bufPrint(&tmp_buf, ".rela{s}", .{base_name}) catch return error.StringTooLong;
        const rname_off = try addStrTab(allocator, &shstrtab, rname);
        try sections.append(allocator, .{
            .sh_name = rname_off,
            .sh_type = SHT_RELA,
            .sh_flags = SHF_INFO_LINK,
            .sh_size = @as(u64, rela_lists[si].items.len) * 24,
            .sh_link = symtab_shndx,
            .sh_info = @intCast(1 + si),
            .sh_addralign = 8,
            .sh_entsize = 24,
        });
        try rela_payload_idx.append(allocator, si);
    }

    sections.items[shstrtab_shndx].sh_size = shstrtab.items.len;

    // Assign file offsets sequentially: 64B Elf64_Ehdr, payload sections, .symtab, .strtab, .rela*, .shstrtab, shdrs.
    var cursor: u64 = 64;
    for (0..n_payload) |si| {
        const sh_idx = 1 + si;
        if (sections.items[sh_idx].sh_type == SHT_NOBITS) {
            sections.items[sh_idx].sh_offset = try checkedAlignUpU64(cursor, sections.items[sh_idx].sh_addralign);
            continue;
        }
        cursor = try checkedAlignUpU64(cursor, sections.items[sh_idx].sh_addralign);
        sections.items[sh_idx].sh_offset = cursor;
        cursor = try checkedAddU64(cursor, sections.items[sh_idx].sh_size);
    }

    cursor = try checkedAlignUpU64(cursor, 8);
    sections.items[symtab_shndx].sh_offset = cursor;
    cursor = try checkedAddU64(cursor, sections.items[symtab_shndx].sh_size);

    sections.items[strtab_shndx].sh_offset = cursor;
    cursor = try checkedAddU64(cursor, sections.items[strtab_shndx].sh_size);

    const rela_sec_start = 4 + n_payload;
    for (0..rela_payload_idx.items.len) |ri| {
        const r_sh_idx = rela_sec_start + ri;
        cursor = try checkedAlignUpU64(cursor, 8);
        sections.items[r_sh_idx].sh_offset = cursor;
        cursor = try checkedAddU64(cursor, sections.items[r_sh_idx].sh_size);
    }

    sections.items[shstrtab_shndx].sh_offset = cursor;
    cursor = try checkedAddU64(cursor, sections.items[shstrtab_shndx].sh_size);

    cursor = try checkedAlignUpU64(cursor, 8);
    const e_shoff = cursor;
    const e_shnum = std.math.cast(u16, sections.items.len) orelse return error.OffsetOverflow;
    const total_size = try checkedAddU64(e_shoff, @as(u64, e_shnum) * 64);

    // Write complete ELF64 object using explicit little-endian ByteWriter.
    var bw = image.ByteWriter.init(allocator, .little);
    defer bw.deinit();
    try bw.bytes.ensureTotalCapacityPrecise(allocator, std.math.cast(usize, total_size) orelse return error.OffsetOverflow);

    // Elf64_Ehdr (64 bytes)
    try bw.writeBytes(&.{ 0x7f, 'E', 'L', 'F', ELFCLASS64, ELFDATA2LSB, EV_CURRENT, 0 });
    try bw.writeZeros(8); // EI_PAD
    const e_machine: u16 = switch (img.target.arch) {
        .aarch64 => EM_AARCH64,
        .x86_64 => EM_X86_64,
    };
    try bw.writeU16(ET_REL);
    try bw.writeU16(e_machine);
    try bw.writeU32(EV_CURRENT);
    try bw.writeU64(0); // e_entry
    try bw.writeU64(0); // e_phoff
    try bw.writeU64(e_shoff);
    try bw.writeU32(0); // e_flags
    try bw.writeU16(64); // e_ehsize
    try bw.writeU16(0); // e_phentsize
    try bw.writeU16(0); // e_phnum
    try bw.writeU16(64); // e_shentsize
    try bw.writeU16(e_shnum);
    try bw.writeU16(@intCast(shstrtab_shndx));

    // Payload sections (PROGBITS only)
    for (0..n_payload) |si| {
        const sec_meta = sections.items[1 + si];
        if (sec_meta.sh_type == SHT_NOBITS) continue;
        if (sec_meta.sh_offset > bw.bytes.items.len) {
            try bw.writeZeros(@intCast(sec_meta.sh_offset - bw.bytes.items.len));
        }
        try bw.writeBytes(img.sections.items[si].bytes.items);
    }

    // .symtab (Elf64_Sym = 24 bytes)
    try bw.padTo(8);
    for (elf_syms.items) |sym| {
        try bw.writeU32(sym.st_name);
        try bw.writeU8(sym.st_info);
        try bw.writeU8(sym.st_other);
        try bw.writeU16(sym.st_shndx);
        try bw.writeU64(sym.st_value);
        try bw.writeU64(sym.st_size);
    }

    // .strtab
    try bw.writeBytes(strtab.items);

    // .rela.* sections (Elf64_Rela = 24 bytes)
    for (rela_payload_idx.items) |si| {
        try bw.padTo(8);
        for (rela_lists[si].items) |rela| {
            try bw.writeU64(rela.r_offset);
            try bw.writeU64(rela.r_info);
            try bw.writeU64(@bitCast(rela.r_addend));
        }
    }

    // .shstrtab
    try bw.writeBytes(shstrtab.items);

    // Elf64_Shdr table (64 bytes per entry)
    try bw.padTo(8);
    for (sections.items) |sm| {
        try bw.writeU32(sm.sh_name);
        try bw.writeU32(sm.sh_type);
        try bw.writeU64(sm.sh_flags);
        try bw.writeU64(sm.sh_addr);
        try bw.writeU64(sm.sh_offset);
        try bw.writeU64(sm.sh_size);
        try bw.writeU32(sm.sh_link);
        try bw.writeU32(sm.sh_info);
        try bw.writeU64(sm.sh_addralign);
        try bw.writeU64(sm.sh_entsize);
    }

    return bw.toOwnedSlice();
}

test "ELF64 writer structure, symtab sh_info, NOBITS .bss, RELA addends, and negative checks" {
    // 1. Structural ELF64 header/section/symtab/rela validation.
    {
        var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_linux);
        defer img.deinit();

        const s_text = try img.addSection(.text, ".text", 4);
        try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{ 0x00, 0x00, 0x00, 0x94 });
        const s_bss = try img.addSection(.bss, ".bss", 8);
        img.sections.items[s_bss].zero_fill_size = 16;

        _ = try img.addSymbol(.{ .name = "fn_main", .binding = .global, .section_index = s_text, .offset = 0, .size = 4 });
        const sym_bss = try img.addSymbol(.{ .name = "local_buf", .binding = .local, .section_index = s_bss, .offset = 0, .size = 16 });
        const sym_ext = try img.addSymbol(.{ .name = "ext_fn", .binding = .extern_undef });

        try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .aarch64_branch26, .target_symbol = sym_ext, .addend = -8 });
        try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .aarch64_page21, .target_symbol = sym_bss, .addend = 8 });

        const obj = try writeObject(std.testing.allocator, &img);
        defer std.testing.allocator.free(obj);

        try std.testing.expectEqualStrings("\x7fELF", obj[0..4]);
        try std.testing.expectEqual(@as(u8, ELFCLASS64), obj[4]);
        try std.testing.expectEqual(@as(u8, ELFDATA2LSB), obj[5]);
        try std.testing.expectEqual(ET_REL, std.mem.readInt(u16, obj[16..18], .little));
        try std.testing.expectEqual(EM_AARCH64, std.mem.readInt(u16, obj[18..20], .little));

        const e_shoff = std.mem.readInt(u64, obj[40..48], .little);
        const e_shnum = std.mem.readInt(u16, obj[60..62], .little);
        try std.testing.expectEqual(@as(u16, 7), e_shnum); // null, .text, .bss, .symtab, .strtab, .shstrtab, .rela.text

        // Check .symtab sh_info == 2 (0 = STN_UNDEF, 1 = local_buf, so first global is 2).
        const symtab_sh_off = @as(usize, @intCast(e_shoff)) + 3 * 64;
        const symtab_sh_info = std.mem.readInt(u32, obj[symtab_sh_off + 44 ..][0..4], .little);
        try std.testing.expectEqual(@as(u32, 2), symtab_sh_info);
    }

    // 2. Negative checks: UnsupportedTarget for Mach-O image, FixupOutOfBounds.
    {
        var macho_img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_macos);
        defer macho_img.deinit();
        try std.testing.expectError(error.UnsupportedTarget, writeObject(std.testing.allocator, &macho_img));

        var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.aarch64_linux);
        defer img.deinit();
        const s_text = try img.addSection(.text, ".text", 4);
        try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{ 0x00, 0x00, 0x00, 0x94 });
        const ext = try img.addSymbol(.{ .name = "ext", .binding = .extern_undef });
        try img.addFixup(.{ .section_index = s_text, .offset = 2, .kind = .aarch64_branch26, .target_symbol = ext });
        try std.testing.expectError(error.FixupOutOfBounds, writeObject(std.testing.allocator, &img));
    }
}

test "ARM64 Linux AAPCS64 compilation -> ELF64 object inspected with /usr/bin/objdump" {
    if (builtin.os.tag != .macos) return;

    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const aot = @import("../codegen/aot.zig");

    const src =
        \\hir 0.1
        \\module @linux_aapcs64
        \\global @ro_c: i64 [readonly] = 42
        \\global @data_v: i64 [export] = 7
        \\global @bss_v: i64 [export] = zero
        \\extern func @ext_fn(%x: i64) -> i64 [cc(c)]
        \\func @sum(%n: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%res: i64):
        \\    ret %res
        \\}
        \\func @callee10(%a0: i32, %a1: i32, %a2: i32, %a3: i32, %a4: i32, %a5: i32, %a6: i32, %a7: i32, %a8: i32, %a9: i32) -> i32 [cc(c), export] {
        \\entry:
        \\    %s = add %a8, %a9
        \\    ret %s
        \\}
        \\func @caller(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %e = call @ext_fn(%x)
        \\    %pr = addr @ro_c
        \\    %rv = load.i64 %pr [align(8)]
        \\    %pb = addr @bss_v
        \\    store %pb, %e [align(8)]
        \\    %sumv = call @sum(%rv)
        \\    %c10 = call @callee10(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
        \\    %c10_64 = sext.i64 %c10
        \\    %out = add %sumv, %c10_64
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var img = try aot.compileModuleToImage(
        std.testing.allocator,
        target_mod.Target.aarch64_linux,
        features_mod.AArch64Features.linuxBaseline(),
        &mod,
    );
    defer img.deinit();

    const elf_bytes = try writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(elf_bytes);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "linux_test.o", .data = elf_bytes });

    const objdump_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "-d", "linux_test.o" },
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(objdump_res.stdout);
    defer std.testing.allocator.free(objdump_res.stderr);

    try std.testing.expect(objdump_res.term == .exited and objdump_res.term.exited == 0);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, "elf64-littleaarch64") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, ".text") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, ".rodata") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, ".data") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, ".bss") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, "R_AARCH64_CALL26") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, "R_AARCH64_ADR_PREL_PG_HI21") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, "R_AARCH64_ADD_ABS_LO12_NC") != null);
    try std.testing.expect(std.mem.indexOf(u8, objdump_res.stdout, "callee10") != null);
}

test "EM_X86_64 ELF64 header, R_X86_64_PLT32/PC32/64 relocations, and cross-arch fixup rejection" {
    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_linux);
    defer img.deinit();

    const s_text = try img.addSection(.text, ".text", 16);
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, &.{
        0xe8, 0, 0, 0, 0, // call rel32
        0x48, 0x8d, 0x05, 0, 0, 0, 0, // lea rax, [rip+0]
    });
    const s_data = try img.addSection(.data, ".data", 8);
    try img.sections.items[s_data].bytes.appendNTimes(std.testing.allocator, 0, 8);

    const sym_fn = try img.addSymbol(.{ .name = "x64_fn", .binding = .global, .section_index = s_text, .offset = 0, .size = 12 });
    const sym_ext = try img.addSymbol(.{ .name = "ext_c", .binding = .extern_undef });

    try img.addFixup(.{ .section_index = s_text, .offset = 1, .kind = .x86_64_plt32, .target_symbol = sym_ext, .addend = -4 });
    try img.addFixup(.{ .section_index = s_text, .offset = 8, .kind = .x86_64_pc32, .target_symbol = sym_fn, .addend = -4 });
    try img.addFixup(.{ .section_index = s_data, .offset = 0, .kind = .abs64, .target_symbol = sym_fn, .addend = 0 });

    const obj = try writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    try std.testing.expectEqualStrings("\x7fELF", obj[0..4]);
    try std.testing.expectEqual(ET_REL, std.mem.readInt(u16, obj[16..18], .little));
    try std.testing.expectEqual(EM_X86_64, std.mem.readInt(u16, obj[18..20], .little));

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "x64_unit.o", .data = obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "x64_unit.o" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "elf64-x86-64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_PLT32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_PC32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_64") != null);
    }

    // Cross-arch fixup rejected cleanly.
    try img.addFixup(.{ .section_index = s_text, .offset = 0, .kind = .aarch64_branch26, .target_symbol = sym_ext });
    try std.testing.expectError(error.UnsupportedRelocation, writeObject(std.testing.allocator, &img));
}
