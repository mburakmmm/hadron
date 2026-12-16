const std = @import("std");
const builtin = @import("builtin");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const features_mod = @import("../target/features.zig");
const regalloc = @import("../mir/regalloc.zig");
const selector = @import("../targets/aarch64/selector.zig");
const aarch64_combines = @import("../targets/aarch64/combines.zig");
const frame = @import("../targets/aarch64/frame.zig");
const emit = @import("../targets/aarch64/emit.zig");
const x64_abi = @import("../targets/x86_64/abi.zig");
const x64_codegen = @import("../targets/x86_64/codegen.zig");
const image = @import("../object/image.zig");
const macho = @import("../object/macho.zig");
const elf = @import("../object/elf.zig");
const coff = @import("../object/coff.zig");

pub const AotOptions = struct {
    opt_level: u8 = 0,
};

pub const AotError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    UnsupportedInstruction,
    UnsupportedAbiSignature,
    FunctionIsDeclaration,
    LayoutOverflow,
    MirVerifyFailed,
    ScratchExhausted,
    ImpossibleConstraint,
    FrameOverflow,
    UnsupportedOpcode,
    InvalidOperand,
    InvalidRegister,
    ImmediateOutOfRange,
    UnalignedOffset,
    BranchOutOfRange,
    InvalidGlobalInitializer,
    InvalidAlignment,
    InvalidImage,
    FixupOutOfBounds,
    AddendOutOfRange,
    UnsupportedRelocation,
    RelocationOverflow,
    OffsetOverflow,
    DuplicateSymbol,
    InvalidSymbol,
    StringTooLong,
    IdOverflow,
    OutOfMemory,
};

const PendingFixup = struct {
    section_kind: image.SectionKind,
    offset: u64,
    kind: image.FixupKind,
    symbol_name: []const u8,
    addend: i64 = 0,
};

fn ensureSection(
    img: *image.EncodedImage,
    sec_opt: *?u32,
    kind: image.SectionKind,
    name: []const u8,
    align_bytes: u32,
) !u32 {
    if (sec_opt.*) |idx| {
        if (align_bytes > img.sections.items[idx].align_bytes) {
            img.sections.items[idx].align_bytes = align_bytes;
        }
        return idx;
    }
    const idx = try img.addSection(kind, name, align_bytes);
    sec_opt.* = idx;
    return idx;
}

fn padArrayList(bytes: *std.ArrayList(u8), allocator: std.mem.Allocator, alignment: u32) !u64 {
    const a: usize = @max(@as(u32, 1), alignment);
    const mask = a - 1;
    const cur = bytes.items.len;
    const padded = (cur + mask) & ~mask;
    if (padded > cur) {
        try bytes.appendNTimes(allocator, 0, padded - cur);
    }
    return @intCast(bytes.items.len);
}

fn appendLiteralBytes(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    pool: *const types.TypePool,
    ty_id: ids.TypeId,
    lit: module_mod.Literal,
    out: *std.ArrayList(u8),
) AotError!void {
    const data = pool.get(ty_id) orelse return error.InvalidGlobalInitializer;
    const tl = layout_mod.layoutOf(target, pool, ty_id) catch return error.LayoutOverflow;
    var buf: [16]u8 = @splat(0);

    switch (lit) {
        .boolean => |b| {
            if (tl.size != 1) return error.InvalidGlobalInitializer;
            try out.append(allocator, if (b) 1 else 0);
        },
        .int => |iv| {
            const raw: u128 = @bitCast(iv);
            switch (tl.size) {
                1 => try out.append(allocator, @truncate(raw)),
                2 => {
                    std.mem.writeInt(u16, buf[0..2], @truncate(raw), target.endian);
                    try out.appendSlice(allocator, buf[0..2]);
                },
                4 => {
                    std.mem.writeInt(u32, buf[0..4], @truncate(raw), target.endian);
                    try out.appendSlice(allocator, buf[0..4]);
                },
                8 => {
                    std.mem.writeInt(u64, buf[0..8], @truncate(raw), target.endian);
                    try out.appendSlice(allocator, buf[0..8]);
                },
                else => return error.InvalidGlobalInitializer,
            }
        },
        .null_ptr => {
            try out.appendNTimes(allocator, 0, @intCast(tl.size));
        },
        .float_f64 => |f| {
            if (data == .f32) {
                const f32v: f32 = @floatCast(f);
                const bits: u32 = @bitCast(f32v);
                std.mem.writeInt(u32, buf[0..4], bits, target.endian);
                try out.appendSlice(allocator, buf[0..4]);
            } else if (data == .f64) {
                const bits: u64 = @bitCast(f);
                std.mem.writeInt(u64, buf[0..8], bits, target.endian);
                try out.appendSlice(allocator, buf[0..8]);
            } else {
                return error.InvalidGlobalInitializer;
            }
        },
        .float_bits => |fb| {
            if (data == .f32) {
                std.mem.writeInt(u32, buf[0..4], @truncate(fb.bits), target.endian);
                try out.appendSlice(allocator, buf[0..4]);
            } else if (data == .f64) {
                std.mem.writeInt(u64, buf[0..8], fb.bits, target.endian);
                try out.appendSlice(allocator, buf[0..8]);
            } else {
                return error.InvalidGlobalInitializer;
            }
        },
    }
}

fn emitGlobalInitializer(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mod: *const module_mod.Module,
    ty_id: ids.TypeId,
    gi: module_mod.GlobalInit,
    sec_kind: image.SectionKind,
    out: *std.ArrayList(u8),
    pending: *std.ArrayList(PendingFixup),
) AotError!void {
    const start_len = out.items.len;
    const tl = layout_mod.layoutOf(target, &mod.types, ty_id) catch return error.LayoutOverflow;
    const data = mod.types.get(ty_id) orelse return error.InvalidGlobalInitializer;

    switch (gi) {
        .zero => {
            try out.appendNTimes(allocator, 0, @intCast(tl.size));
        },
        .scalar => |lit| {
            try appendLiteralBytes(allocator, target, &mod.types, ty_id, lit, out);
        },
        .addr_sym => |sym_id| {
            const sym_name = mod.symbols.resolve(sym_id) orelse return error.InvalidGlobalInitializer;
            const off: u64 = @intCast(out.items.len);
            try out.appendNTimes(allocator, 0, @intCast(tl.size));
            if (tl.size != 8) return error.InvalidGlobalInitializer;
            try pending.append(allocator, .{
                .section_kind = sec_kind,
                .offset = off,
                .kind = .abs64,
                .symbol_name = sym_name,
            });
        },
        .aggregate => |agg| {
            const elems = agg.elements.slice(module_mod.GlobalInit, mod.global_init_pool.items);
            if (agg.is_struct) {
                const fields = switch (data) {
                    .struct_type => |st| mod.types.listSlice(st.fields),
                    else => return error.InvalidGlobalInitializer,
                };
                if (elems.len != fields.len) return error.InvalidGlobalInitializer;
                for (elems, fields, 0..) |sub_gi, field_ty, fi| {
                    const f_off = layout_mod.fieldOffset(target, &mod.types, ty_id, @intCast(fi)) catch return error.LayoutOverflow;
                    const desired_len = start_len + @as(usize, @intCast(f_off));
                    if (desired_len > out.items.len) {
                        try out.appendNTimes(allocator, 0, desired_len - out.items.len);
                    }
                    try emitGlobalInitializer(allocator, target, mod, field_ty, sub_gi, sec_kind, out, pending);
                }
            } else {
                const elem_ty = switch (data) {
                    .array => |arr| arr.elem,
                    else => return error.InvalidGlobalInitializer,
                };
                const elem_tl = layout_mod.layoutOf(target, &mod.types, elem_ty) catch return error.LayoutOverflow;
                const stride = (elem_tl.size + elem_tl.@"align" - 1) & ~(@as(u64, elem_tl.@"align") - 1);
                for (elems, 0..) |sub_gi, ei| {
                    const elem_off = ei * @as(usize, @intCast(stride));
                    const desired_len = start_len + elem_off;
                    if (desired_len > out.items.len) {
                        try out.appendNTimes(allocator, 0, desired_len - out.items.len);
                    }
                    try emitGlobalInitializer(allocator, target, mod, elem_ty, sub_gi, sec_kind, out, pending);
                }
            }
            const total_len = start_len + @as(usize, @intCast(tl.size));
            if (total_len > out.items.len) {
                try out.appendNTimes(allocator, 0, total_len - out.items.len);
            }
        },
    }
}

/// Compiles a verified HIR `Module` into an `EncodedImage` with explicit `TargetFeatures`.
pub fn compileModuleToImageWithFeatures(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    mod: *const module_mod.Module,
) AotError!image.EncodedImage {
    return compileModuleToImageWithOptions(allocator, target, features, mod, .{});
}

/// Compiles a verified HIR `Module` into an `EncodedImage` with explicit features and `AotOptions`.
pub fn compileModuleToImageWithOptions(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    mod: *const module_mod.Module,
    opts: AotOptions,
) AotError!image.EncodedImage {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    const is_supported_arch = target.arch == .aarch64 or
        (target.arch == .x86_64 and (target.abi == .sysv or target.abi == .win64));
    if (!is_supported_arch) return error.UnsupportedTarget;
    if (@as(target_mod.Arch, features) != target.arch) return error.UnsupportedTarget;

    var img = image.EncodedImage.init(allocator, target);
    errdefer img.deinit();

    var text_sec: ?u32 = null;
    var rodata_sec: ?u32 = null;
    var data_sec: ?u32 = null;
    var bss_sec: ?u32 = null;

    var sym_map = std.StringHashMap(u32).init(allocator);
    defer sym_map.deinit();

    var pending = std.ArrayList(PendingFixup).empty;
    defer pending.deinit(allocator);

    // 1. Emit globals into .rodata / .data / .bss or record .extern_undef.
    for (mod.globals.items) |g| {
        const name = mod.symbols.resolve(g.name) orelse return error.InvalidSymbol;
        if (g.is_extern) {
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .binding = .extern_undef,
            });
            try sym_map.put(name, sym_idx);
            continue;
        }

        const tl = layout_mod.layoutOf(target, &mod.types, g.ty) catch return error.LayoutOverflow;
        const g_align = @max(tl.@"align", g.attrs.align_bytes orelse 1);
        const binding: image.SymbolBinding = if (g.attrs.is_export) .global else .local;

        const is_zero = (g.init == null or g.init.? == .zero);
        if (is_zero) {
            const sec_idx = try ensureSection(&img, &bss_sec, .bss, "__bss", g_align);
            const cur = img.sections.items[sec_idx].zero_fill_size;
            const aligned = (cur + g_align - 1) & ~(@as(u64, g_align) - 1);
            img.sections.items[sec_idx].zero_fill_size = aligned + tl.size;
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .binding = binding,
                .section_index = sec_idx,
                .offset = aligned,
                .size = tl.size,
            });
            try sym_map.put(name, sym_idx);
        } else {
            const sec_kind: image.SectionKind = if (g.attrs.is_readonly) .rodata else .data;
            const sec_ptr = if (sec_kind == .rodata) &rodata_sec else &data_sec;
            const sec_name = if (sec_kind == .rodata) "__const" else "__data";
            const sec_idx = try ensureSection(&img, sec_ptr, sec_kind, sec_name, g_align);
            const sec = &img.sections.items[sec_idx];
            const sym_off = try padArrayList(&sec.bytes, allocator, g_align);
            try emitGlobalInitializer(allocator, target, mod, g.ty, g.init.?, sec_kind, &sec.bytes, &pending);
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .binding = binding,
                .section_index = sec_idx,
                .offset = sym_off,
                .size = tl.size,
            });
            try sym_map.put(name, sym_idx);
        }
    }

    // 2. Compile functions (or record declarations as .extern_undef).
    for (mod.functions.items) |*func| {
        const name = mod.symbols.resolve(func.name) orelse return error.InvalidSymbol;
        if (func.is_declaration) {
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .binding = .extern_undef,
            });
            try sym_map.put(name, sym_idx);
            continue;
        }

        const text_align: u32 = if (target.arch == .x86_64) 16 else 4;
        const sec_idx = try ensureSection(&img, &text_sec, .text, "__text", text_align);
        if (target.arch == .aarch64) {
            var mf = try selector.selectFunction(allocator, target, features.aarch64, mod, func);
            defer mf.deinit();

            if (opts.opt_level >= 1) {
                _ = try aarch64_combines.run(allocator, &mf);
            }
            const strategy: regalloc.AllocStrategy = if (opts.opt_level >= 2) .priority_backtracking else .linear_scan;
            const alloc_res = try regalloc.allocateWithStrategy(allocator, target, &mf, strategy);
            const flayout = try frame.buildFrameLayout(&mf, alloc_res, false);
            var emitted = try emit.emitFunction(allocator, mod, &mf, &flayout);
            defer emitted.deinit();

            try appendCompiledFunction(
                allocator,
                &img,
                &sym_map,
                &pending,
                sec_idx,
                name,
                func.attrs.is_export,
                text_align,
                emitted.code,
                emitted.fixups,
            );
        } else {
            var emitted = try x64_codegen.compileFunction(
                allocator,
                target,
                features.x86_64,
                mod,
                func,
            );
            defer emitted.deinit();

            try appendCompiledFunction(
                allocator,
                &img,
                &sym_map,
                &pending,
                sec_idx,
                name,
                func.attrs.is_export,
                text_align,
                emitted.code,
                emitted.fixups,
            );
        }
    }

    // 3. Resolve all pending fixups (lazily declaring implicit runtime helpers like memcpy/memmove/memset).
    for (pending.items) |pf| {
        const sec_idx: u32 = switch (pf.section_kind) {
            .text => text_sec.?,
            .rodata => rodata_sec.?,
            .data => data_sec.?,
            .bss => unreachable,
        };
        const target_sym = sym_map.get(pf.symbol_name) orelse blk: {
            const sym_idx = try img.addSymbol(.{
                .name = pf.symbol_name,
                .binding = .extern_undef,
            });
            try sym_map.put(pf.symbol_name, sym_idx);
            break :blk sym_idx;
        };
        try img.addFixup(.{
            .section_index = sec_idx,
            .offset = pf.offset,
            .kind = pf.kind,
            .target_symbol = target_sym,
            .addend = pf.addend,
        });
    }

    try img.validate();
    return img;
}

/// Compiles a verified HIR `Module` into an `EncodedImage` (legacy AArch64-features helper).
pub fn compileModuleToImage(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.AArch64Features,
    mod: *const module_mod.Module,
) AotError!image.EncodedImage {
    const tf: features_mod.TargetFeatures = switch (target.arch) {
        .aarch64 => .{ .aarch64 = features },
        .x86_64 => .{ .x86_64 = x64_abi.X86_64Features.baseline() },
    };
    return compileModuleToImageWithFeatures(allocator, target, tf, mod);
}

/// Compiles a verified HIR `Module` into relocatable object file bytes using explicit `TargetFeatures`.
pub fn compileModuleToObjectWithFeatures(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    mod: *const module_mod.Module,
) AotError![]u8 {
    return compileModuleToObjectWithOptions(allocator, target, features, mod, .{});
}

/// Compiles a verified HIR `Module` into relocatable object file bytes using explicit `TargetFeatures` and `AotOptions`.
pub fn compileModuleToObjectWithOptions(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    mod: *const module_mod.Module,
    opts: AotOptions,
) AotError![]u8 {
    const supported = switch (target.arch) {
        .aarch64 => target.object_format == .macho or target.object_format == .elf,
        .x86_64 => (target.abi == .sysv and target.object_format == .elf) or (target.abi == .win64 and target.object_format == .coff),
    };
    if (!supported) {
        return error.UnsupportedTarget;
    }
    var img = try compileModuleToImageWithOptions(allocator, target, features, mod, opts);
    defer img.deinit();
    return switch (target.object_format) {
        .macho => try macho.writeObject(allocator, &img),
        .elf => try elf.writeObject(allocator, &img),
        .coff => try coff.writeObject(allocator, &img),
    };
}

/// Compiles a verified HIR `Module` into relocatable object file bytes for `target`.
pub fn compileModuleToObject(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.AArch64Features,
    mod: *const module_mod.Module,
) AotError![]u8 {
    const tf: features_mod.TargetFeatures = switch (target.arch) {
        .aarch64 => .{ .aarch64 = features },
        .x86_64 => .{ .x86_64 = x64_abi.X86_64Features.baseline() },
    };
    return compileModuleToObjectWithFeatures(allocator, target, tf, mod);
}

fn appendCompiledFunction(
    allocator: std.mem.Allocator,
    img: *image.EncodedImage,
    sym_map: *std.StringHashMap(u32),
    pending: *std.ArrayList(PendingFixup),
    sec_idx: u32,
    name: []const u8,
    is_export: bool,
    text_align: u32,
    code: []const u8,
    fixups: anytype,
) AotError!void {
    const sec = &img.sections.items[sec_idx];
    const fn_off = try padArrayList(&sec.bytes, allocator, text_align);
    try sec.bytes.appendSlice(allocator, code);

    const binding: image.SymbolBinding = if (is_export) .global else .local;
    const sym_idx = try img.addSymbol(.{
        .name = name,
        .binding = binding,
        .section_index = sec_idx,
        .offset = fn_off,
        .size = code.len,
    });
    try sym_map.put(name, sym_idx);

    for (fixups) |fix| {
        try pending.append(allocator, .{
            .section_kind = .text,
            .offset = fn_off + fix.offset,
            .kind = fix.kind,
            .symbol_name = fix.symbol_name,
            .addend = fix.addend,
        });
    }
}

test "AOT differential vs interpreter: integer, bitops, checked/sat, switch, stackalloc/memcpy, IEEE FP" {
    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return;

    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @diff_suite
        \\type @Pair = struct<i32, i64>
        \\global @ro_bias: i64 [readonly] = 17
        \\global @rw_counter: i64 [export] = 5
        \\global @bss_val: i64 [export] = zero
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
        \\func @bitops(%x: i64, %s: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r1 = rotl %x, %s
        \\    %r2 = rotr %r1, 3
        \\    %c1 = clz %r2
        \\    %c2 = ctz %r2
        \\    %p = popcnt %r2
        \\    %b1 = bswap %x
        \\    %b2 = bitrev %b1
        \\    %t0 = add %r2, %c1
        \\    %t1 = add %t0, %c2
        \\    %t2 = add %t1, %p
        \\    %t3 = xor %t2, %b2
        \\    ret %t3
        \\}
        \\func @checked_sat(%a: i64, %b: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %v0, %o0 = add.checked.s %a, %b
        \\    %v1, %o1 = mul.checked.s %a, %b
        \\    %s0 = add.saturating.s %a, %b
        \\    %s1 = sub.saturating.u %a, %b
        \\    %ob0 = booltoint.i64 %o0
        \\    %ob1 = booltoint.i64 %o1
        \\    %t0 = add %v0, %v1
        \\    %t1 = xor %t0, %s0
        \\    %t2 = add %t1, %s1
        \\    %t3 = add %t2, %ob0
        \\    %t4 = add %t3, %ob1
        \\    ret %t4
        \\}
        \\func @switch_mem(%sel: i32, %val: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %buf = stackalloc.@Pair 2 [align(8)]
        \\    %p1 = ptrindex.@Pair %buf, 1
        \\    %f = fieldaddr.@Pair %buf, 1
        \\    store %f, %val [align(8)]
        \\    %f2 = fieldaddr.@Pair %p1, 1
        \\    memcpy %f2, %f, 8
        \\    %loaded = load.i64 %f2 [align(8)]
        \\    switch %sel, def(%loaded), [0: c0(%loaded), 2: c2(%loaded), 5: c5(%loaded)]
        \\c0(%v0: i64):
        \\    %r0 = add %v0, 100
        \\    ret %r0
        \\c2(%v2: i64):
        \\    %r2 = mul %v2, 3
        \\    ret %r2
        \\c5(%v5: i64):
        \\    %r5 = sub %v5, 7
        \\    ret %r5
        \\def(%vd: i64):
        \\    %p_bias = addr @ro_bias
        \\    %bias = load.i64 %p_bias [align(8)]
        \\    %rd = add %vd, %bias
        \\    ret %rd
        \\}
        \\func @fp_ieee(%a: f64, %b: f64, %c: f64) -> i64 [cc(c), export] {
        \\entry:
        \\    %s = fma %a, %b, %c
        \\    %r = froundeven %s
        \\    %cs = fcopysign %r, %b
        \\    %b_nan = fisnan %cs
        \\    %b_inf = fisinf %cs
        \\    %b_fin = fisfinite %cs
        \\    %b_neg = fsignbit %cs
        \\    %b_one = fcmp.one %a, %b
        \\    %b_ueq = fcmp.ueq %a, %b
        \\    %sat = fptosi.saturating.i64 %cs
        \\    %k1 = const.i64 1
        \\    %k2 = const.i64 2
        \\    %k4 = const.i64 4
        \\    %k8 = const.i64 8
        \\    %k16 = const.i64 16
        \\    %k32 = const.i64 32
        \\    %c0 = select %b_nan, %k1, 0
        \\    %c1 = select %b_inf, %k2, 0
        \\    %c2 = select %b_fin, %k4, 0
        \\    %c3 = select %b_neg, %k8, 0
        \\    %c4 = select %b_one, %k16, 0
        \\    %c5 = select %b_ueq, %k32, 0
        \\    %m0 = or %c0, %c1
        \\    %m1 = or %m0, %c2
        \\    %m2 = or %m1, %c3
        \\    %m3 = or %m2, %c4
        \\    %m4 = or %m3, %c5
        \\    %out = add %sat, %m4
        \\    ret %out
        \\}
        \\func @trap_div0(%a: i64, %b: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %q = sdiv %a, %b
        \\    ret %q
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const t = target_mod.Target.aarch64_macos;
    const f = features_mod.AArch64Features.appleBaseline();

    // Interpreter reference values
    var r_sum = try interp.runFunction(std.testing.allocator, &mod, "sum", &.{.{ .i64_val = 100 }}, .{});
    defer r_sum.deinit();
    var r_bit = try interp.runFunction(std.testing.allocator, &mod, "bitops", &.{ .{ .i64_val = 0x1234_5678_9abc_def0 }, .{ .i64_val = 11 } }, .{});
    defer r_bit.deinit();
    var r_chk = try interp.runFunction(std.testing.allocator, &mod, "checked_sat", &.{ .{ .i64_val = @bitCast(@as(i64, std.math.maxInt(i64) - 5)) }, .{ .i64_val = 10 } }, .{});
    defer r_chk.deinit();
    var r_sw0 = try interp.runFunction(std.testing.allocator, &mod, "switch_mem", &.{ .{ .i32_val = 2 }, .{ .i64_val = 40 } }, .{});
    defer r_sw0.deinit();
    var r_swd = try interp.runFunction(std.testing.allocator, &mod, "switch_mem", &.{ .{ .i32_val = 99 }, .{ .i64_val = 40 } }, .{});
    defer r_swd.deinit();
    var r_fp1 = try interp.runFunction(std.testing.allocator, &mod, "fp_ieee", &.{
        .{ .f64_bits = @bitCast(@as(f64, 2.5)) },
        .{ .f64_bits = @bitCast(@as(f64, -3.5)) },
        .{ .f64_bits = @bitCast(@as(f64, 1.25)) },
    }, .{});
    defer r_fp1.deinit();
    var r_fp_nan = try interp.runFunction(std.testing.allocator, &mod, "fp_ieee", &.{
        .{ .f64_bits = 0x7ff8_0000_0000_0000 },
        .{ .f64_bits = @bitCast(@as(f64, 1.0)) },
        .{ .f64_bits = @bitCast(@as(f64, 0.0)) },
    }, .{});
    defer r_fp_nan.deinit();
    var r_trap = try interp.runFunction(std.testing.allocator, &mod, "trap_div0", &.{ .{ .i64_val = 10 }, .{ .i64_val = 0 } }, .{});
    defer r_trap.deinit();
    try std.testing.expect(r_trap.status == .trapped);

    const obj = try compileModuleToObject(std.testing.allocator, t, f, &mod);
    defer std.testing.allocator.free(obj);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const harness = try std.fmt.allocPrint(std.testing.allocator,
        \\#include <stdint.h>
        \\#include <stdio.h>
        \\#include <math.h>
        \\#include <unistd.h>
        \\#include <sys/wait.h>
        \\#include <signal.h>
        \\extern int64_t sum(int64_t);
        \\extern int64_t bitops(int64_t, int64_t);
        \\extern int64_t checked_sat(int64_t, int64_t);
        \\extern int64_t switch_mem(int32_t, int64_t);
        \\extern int64_t fp_ieee(double, double, double);
        \\extern int64_t trap_div0(int64_t, int64_t);
        \\extern int64_t rw_counter;
        \\extern int64_t bss_val;
        \\int main(void) {{
        \\    if (sum(100) != (int64_t){d}ULL) return 1;
        \\    if ((uint64_t)bitops((int64_t)0x123456789abcdef0ULL, 11) != {d}ULL) return 2;
        \\    if ((uint64_t)checked_sat((int64_t)0x7ffffffffffffffaULL, 10) != {d}ULL) return 3;
        \\    if ((uint64_t)switch_mem(2, 40) != {d}ULL) return 4;
        \\    if ((uint64_t)switch_mem(99, 40) != {d}ULL) return 5;
        \\    if ((uint64_t)fp_ieee(2.5, -3.5, 1.25) != {d}ULL) return 6;
        \\    if ((uint64_t)fp_ieee(NAN, 1.0, 0.0) != {d}ULL) return 7;
        \\    if (rw_counter != 5 || bss_val != 0) return 8;
        \\    pid_t pid = fork();
        \\    if (pid == 0) {{
        \\        volatile int64_t z = trap_div0(10, 0);
        \\        (void)z;
        \\        _exit(0);
        \\    }}
        \\    int status = 0;
        \\    waitpid(pid, &status, 0);
        \\    if (!WIFSIGNALED(status) || WTERMSIG(status) != SIGTRAP) return 9;
        \\    return 0;
        \\}}
    , .{
        r_sum.status.returned[0].i64_val,
        r_bit.status.returned[0].i64_val,
        r_chk.status.returned[0].i64_val,
        r_sw0.status.returned[0].i64_val,
        r_swd.status.returned[0].i64_val,
        r_fp1.status.returned[0].i64_val,
        r_fp_nan.status.returned[0].i64_val,
    });
    defer std.testing.allocator.free(harness);

    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "diff_suite.o", .data = obj });
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver.c", .data = harness });

    const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{ "/usr/bin/cc", "driver.c", "diff_suite.o", "-o", "diff_bin" },
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(cc_res.stdout);
    defer std.testing.allocator.free(cc_res.stderr);
    try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

    const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{"./diff_bin"},
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(run_res.stdout);
    defer std.testing.allocator.free(run_res.stderr);
    try std.testing.expect(run_res.term == .exited and run_res.term.exited == 0);
}

test "AOT bidirectional C calls (10-arg stack, callee-save) and multi-object HIR linking" {
    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return;

    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src_a =
        \\hir 0.1
        \\module @mod_a
        \\global @g_bias: i64 [export] = 1000
        \\func @scale_add(%x: i64, %y: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %p = mul %x, 3
        \\    %s = add %p, %y
        \\    ret %s
        \\}
    ;

    const src_b =
        \\hir 0.1
        \\module @mod_b
        \\extern global @g_bias: i64
        \\extern func @c_mix(%a: i64, %b: i64, %d: f64) -> f64 [cc(c)]
        \\extern func @scale_add(%x: i64, %y: i64) -> i64 [cc(c)]
        \\func @sum10(%a0: i64, %a1: i64, %a2: i64, %a3: i64, %a4: i64, %a5: i64, %a6: i64, %a7: i64, %a8: i64, %a9: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %s0 = add %a0, %a1
        \\    %s1 = add %s0, %a2
        \\    %s2 = add %s1, %a3
        \\    %s3 = add %s2, %a4
        \\    %s4 = add %s3, %a5
        \\    %s5 = add %s4, %a6
        \\    %s6 = add %s5, %a7
        \\    %s7 = add %s6, %a8
        \\    %s8 = add %s7, %a9
        \\    ret %s8
        \\}
        \\func @pipeline(%x: i64, %y: i64, %d: f64) -> i64 [cc(c), export] {
        \\entry:
        \\    %h1 = call @scale_add(%x, %y)
        \\    %m = call @c_mix(%x, %y, %d)
        \\    %mi = fptosi.i64 %m
        \\    %pb = addr @g_bias
        \\    %bias = load.i64 %pb [align(8)]
        \\    %s10 = call @sum10(1, 2, 3, 4, 5, 6, 7, 8, %h1, %mi)
        \\    %out = add %s10, %bias
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod_a = try parser.parse(&ctx, src_a, &diags);
    defer mod_a.deinit();
    try verifier.verify(&mod_a, &diags, .{});

    var mod_b = try parser.parse(&ctx, src_b, &diags);
    defer mod_b.deinit();
    try verifier.verify(&mod_b, &diags, .{});

    const t = target_mod.Target.aarch64_macos;
    const f = features_mod.AArch64Features.appleBaseline();

    const obj_a = try compileModuleToObject(std.testing.allocator, t, f, &mod_a);
    defer std.testing.allocator.free(obj_a);
    const obj_b = try compileModuleToObject(std.testing.allocator, t, f, &mod_b);
    defer std.testing.allocator.free(obj_b);

    // x86_64-linux emits ELF64 (EM_X86_64 = 62); x86_64-windows emits COFF (IMAGE_FILE_MACHINE_AMD64 = 0x8664).
    const obj_x64 = try compileModuleToObject(std.testing.allocator, target_mod.Target.x86_64_linux, f, &mod_a);
    defer std.testing.allocator.free(obj_x64);
    try std.testing.expectEqualSlices(u8, "\x7fELF", obj_x64[0..4]);
    try std.testing.expectEqual(@as(u8, 62), obj_x64[18]);

    const obj_win = try compileModuleToObject(std.testing.allocator, target_mod.Target.x86_64_windows, f, &mod_a);
    defer std.testing.allocator.free(obj_win);
    try std.testing.expectEqual(@as(u8, 0x64), obj_win[0]);
    try std.testing.expectEqual(@as(u8, 0x86), obj_win[1]);

    // Mismatched ABI/object format rejected cleanly.
    var bad_tgt = target_mod.Target.x86_64_windows;
    bad_tgt.object_format = .macho;
    try std.testing.expectError(error.UnsupportedTarget, compileModuleToObject(std.testing.allocator, bad_tgt, f, &mod_a));

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "mod_a.o", .data = obj_a });
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "mod_b.o", .data = obj_b });
    try tmp.dir.writeFile(std.testing.io, .{
        .sub_path = "driver.c",
        .data =
        \\#include <stdint.h>
        \\extern int64_t pipeline(int64_t x, int64_t y, double d);
        \\double c_mix(int64_t a, int64_t b, double d) {
        \\    return (double)(a + b) * d;
        \\}
        \\int main(void) {
        \\    // scale_add(4, 5) = 17; c_mix(4, 5, 2.0) = 18.0 -> 18
        \\    // sum10(1..8, 17, 18) = 36 + 35 = 71; + g_bias(1000) = 1071
        \\    if (pipeline(4, 5, 2.0) != 1071) return 1;
        \\    return 0;
        \\}
        ,
    });

    const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{ "/usr/bin/cc", "driver.c", "mod_a.o", "mod_b.o", "-o", "multi_bin" },
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(cc_res.stdout);
    defer std.testing.allocator.free(cc_res.stderr);
    try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

    const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
        .argv = &.{"./multi_bin"},
        .cwd = .{ .dir = tmp.dir },
    });
    defer std.testing.allocator.free(run_res.stdout);
    defer std.testing.allocator.free(run_res.stderr);
    try std.testing.expect(run_res.term == .exited and run_res.term.exited == 0);
}

test "P04 cross-object emission matrix and deterministic bytes across all 4 P0 targets" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @matrix_test
        \\type @Pair = struct<i32, i64>
        \\global @ro_c: i64 [readonly] = 17
        \\global @rw_c: i64 [export] = 5
        \\global @bss_c: i64 [export] = zero
        \\extern func @ext_hook(%a: i64, %b: f64) -> i64 [cc(c)]
        \\func @kernel(%n: i64, %f: f64) -> i64 [cc(c), export] {
        \\entry:
        \\    %buf = stackalloc.@Pair 2 [align(8)]
        \\    %f0 = fieldaddr.@Pair %buf, 1
        \\    store %f0, %n [align(8)]
        \\    %p1 = ptrindex.@Pair %buf, 1
        \\    %f1 = fieldaddr.@Pair %p1, 1
        \\    memcpy %f1, %f0, 8
        \\    %ld = load.i64 %f1 [align(8)]
        \\    %h = call @ext_hook(%ld, %f)
        \\    %prw = addr @rw_c
        \\    %rv = load.i64 %prw [align(8)]
        \\    %pbss = addr @bss_c
        \\    %bv = load.i64 %pbss [align(8)]
        \\    %s0 = add %h, %rv
        \\    %s1 = add %s0, %bv
        \\    ret %s1
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const targets = [_]target_mod.Target{
        target_mod.Target.aarch64_macos,
        target_mod.Target.aarch64_linux,
        target_mod.Target.x86_64_linux,
        target_mod.Target.x86_64_windows,
    };

    for (targets) |tgt| {
        const tf = features_mod.TargetFeatures.baselineFor(tgt);
        const b1 = try compileModuleToObjectWithFeatures(std.testing.allocator, tgt, tf, &mod);
        defer std.testing.allocator.free(b1);
        const b2 = try compileModuleToObjectWithFeatures(std.testing.allocator, tgt, tf, &mod);
        defer std.testing.allocator.free(b2);

        try std.testing.expectEqualSlices(u8, b1, b2);
        switch (tgt.object_format) {
            .macho => try std.testing.expectEqual(@as(u32, 0xfeedfacf), std.mem.readInt(u32, b1[0..4], .little)),
            .elf => {
                try std.testing.expectEqualSlices(u8, "\x7fELF", b1[0..4]);
                const exp_em: u16 = if (tgt.arch == .aarch64) 183 else 62;
                try std.testing.expectEqual(exp_em, std.mem.readInt(u16, b1[18..20], .little));
            },
            .coff => try std.testing.expectEqual(@as(u16, 0x8664), std.mem.readInt(u16, b1[0..2], .little)),
        }
    }
}

test "P05 PIC, global pointer-table data relocations, and local/external calls across all 4 P0 targets" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @pic_data_relocs
        \\type @VTable = struct<fnptr<(i64)->i64, c>, fnptr<(i64)->i64, c>, ptr, ptr>
        \\global @rw_num: i64 [export] = 100
        \\global @bss_num: i64 [export] = zero
        \\extern func @ext_cb(%x: i64) -> i64 [cc(c)]
        \\func @local_helper(%x: i64) -> i64 [cc(c)] {
        \\entry:
        \\    %r = mul %x, 5
        \\    ret %r
        \\}
        \\global @vtable: @VTable [export] = { addr(@local_helper), addr(@ext_cb), addr(@rw_num), addr(@bss_num) }
        \\func @dispatch_table(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %vt = addr @vtable
        \\    %p_f0 = fieldaddr.@VTable %vt, 0
        \\    %p_f1 = fieldaddr.@VTable %vt, 1
        \\    %p_rw = fieldaddr.@VTable %vt, 2
        \\    %p_bs = fieldaddr.@VTable %vt, 3
        \\    %f0 = load.fnptr<(i64)->i64, c> %p_f0 [align(8)]
        \\    %f1 = load.fnptr<(i64)->i64, c> %p_f1 [align(8)]
        \\    %prw = load.ptr %p_rw [align(8)]
        \\    %pbs = load.ptr %p_bs [align(8)]
        \\    %r0 = call.indirect %f0(%x)
        \\    %r1 = call.indirect %f1(%x)
        \\    %vrw = load.i64 %prw [align(8)]
        \\    %nbs = add %vrw, 23
        \\    store %pbs, %nbs [align(8)]
        \\    %vbs = load.i64 %pbs [align(8)]
        \\    %d = call @ext_cb(%r0)
        \\    %t0 = add %r1, %vbs
        \\    %out = add %t0, %d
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

    const targets = [_]target_mod.Target{
        target_mod.Target.aarch64_macos,
        target_mod.Target.aarch64_linux,
        target_mod.Target.x86_64_linux,
        target_mod.Target.x86_64_windows,
    };
    for (targets) |tgt| {
        const obj = try compileModuleToObjectWithFeatures(
            std.testing.allocator,
            tgt,
            features_mod.TargetFeatures.baselineFor(tgt),
            &mod,
        );
        defer std.testing.allocator.free(obj);
        try std.testing.expect(obj.len > 64);
    }

    if (builtin.os.tag == .macos and builtin.cpu.arch == .aarch64) {
        const obj_mac = try compileModuleToObjectWithFeatures(
            std.testing.allocator,
            target_mod.Target.aarch64_macos,
            features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos),
            &mod,
        );
        defer std.testing.allocator.free(obj_mac);

        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "pic_mod.o", .data = obj_mac });
        try tmp.dir.writeFile(std.testing.io, .{
            .sub_path = "driver.c",
            .data =
            \\#include <stdint.h>
            \\extern int64_t bss_num;
            \\extern int64_t dispatch_table(int64_t x);
            \\int64_t ext_cb(int64_t x) { return x + 7; }
            \\int main(void) {
            \\    // local_helper(4)=20, ext_cb(4)=11, bss_num=rw_num+23=123, ext_cb(20)=27 -> 11+123+27 = 161
            \\    if (dispatch_table(4) != 161) return 1;
            \\    if (bss_num != 123) return 2;
            \\    return 0;
            \\}
            ,
        });

        const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/cc", "driver.c", "pic_mod.o", "-o", "pic_bin" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(cc_res.stdout);
        defer std.testing.allocator.free(cc_res.stderr);
        try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

        const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{"./pic_bin"},
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(run_res.stdout);
        defer std.testing.allocator.free(run_res.stderr);
        try std.testing.expect(run_res.term == .exited and run_res.term.exited == 0);
    }
}
