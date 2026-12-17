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
const x64_isel = @import("../targets/x86_64/isel.zig");
const x64_mir_emit = @import("../targets/x86_64/mir_emit.zig");
const image = @import("../object/image.zig");
const macho = @import("../object/macho.zig");
const elf = @import("../object/elf.zig");
const coff = @import("../object/coff.zig");
const xcheck = @import("xcheck.zig");

pub const AotOptions = struct {
    opt_level: u8 = 0,
    /// Forces the x86-64 per-value stack-slot backend (measurement/differential baseline only).
    x86_stack_backend: bool = false,
    /// Optional x86-64 backend counters, accumulated across calls (not owned).
    x86_stats: ?*X86MirStats = null,
};

/// Per-module x86-64 backend counters (H04 evidence): which path compiled each function (the stack
/// path only runs when `x86_stack_backend` forces it) and how many spill stores/reloads the
/// allocator inserted.
pub const X86MirStats = struct {
    mir_functions: u32 = 0,
    stack_functions: u32 = 0,
    spill_stores: u32 = 0,
    spill_reloads: u32 = 0,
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
            var emitted = try compileX86Function(allocator, target, features.x86_64, mod, func, opts, opts.x86_stats);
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

/// Compiles one x86-64 function through selector -> shared MIR regalloc -> emitter. Operations the
/// selector does not implement fail with `UnsupportedInstruction`; the per-value stack-slot backend
/// is used only when `opts.x86_stack_backend` asks for it (measurement/differential baseline).
pub fn compileX86Function(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.X86_64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    opts: AotOptions,
    stats: ?*X86MirStats,
) AotError!x64_codegen.EmittedX64Function {
    if (!opts.x86_stack_backend) {
        if (!features.sse2) return error.UnsupportedInstruction; // x86-64 floating point and vectors use SSE2
        var mf = x64_isel.selectFunction(allocator, target, features, mod, func) catch |err| switch (err) {
            error.MirUnsupported => return error.UnsupportedInstruction,
            else => |e| return e,
        };
        defer mf.deinit();
        const strategy: regalloc.AllocStrategy = if (opts.opt_level >= 2) .priority_backtracking else .linear_scan;
        const res = try regalloc.allocateWithStrategy(allocator, target, &mf, strategy);
        const emitted = x64_mir_emit.emitFunction(allocator, target, mod, &mf) catch |err| switch (err) {
            error.UnsupportedInstruction => return error.UnsupportedInstruction,
            error.LayoutOverflow => return error.LayoutOverflow,
            error.OutOfMemory => return error.OutOfMemory,
        };
        if (stats) |st| {
            st.mir_functions += 1;
            st.spill_stores += res.store_count;
            st.spill_reloads += res.reload_count;
        }
        return emitted;
    }
    if (stats) |st| st.stack_functions += 1;
    return x64_codegen.compileFunction(allocator, target, features, mod, func);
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
        try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
    }
}

test "aarch64 NEON native Mach-O execution matches reference interpreter (SIMD + v0 ABI + invalid_lane trap)" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @neon_exec requires [simd]
        \\
        \\extern func @c_clobber(%x: i64) -> i64 [cc(c)]
        \\
        \\func @neon_v0_abi(%a: vec<4, i32>, %b: vec<4, i32>) -> vec<4, i32> [cc(c), export] {
        \\entry:
        \\    %s = add %a, %b
        \\    %d = sub %s, %b
        \\    %m = mul %s, %d
        \\    %c = call @c_clobber(7)
        \\    %ci = trunc.i32 %c
        \\    %cv = splat.vec<4, i32> %ci
        \\    %out = add %m, %cv
        \\    ret %out
        \\}
        \\
        \\func @neon_i32_kernel(%pa: ptr<host>, %pb: ptr<host>, %pout: ptr<host>, %dyn_idx: i32) -> i32 [cc(c), export] {
        \\entry:
        \\    %va = load.vec<4, i32> %pa [align(16)]
        \\    %vb = load.vec<4, i32> %pb [align(16)]
        \\    %sum = add %va, %vb
        \\    %sh = shuffle %va, %sum, [0, 5, 2, 7]
        \\    %sh2 = insertlane %sh, 99, 1
        \\    store %pout, %sh2 [align(16)]
        \\    %sel = extractlane %sh2, %dyn_idx
        \\    %red = reduce.add %sh2
        \\    %ans = add %sel, %red
        \\    ret %ans
        \\}
        \\
        \\func @neon_f32_kernel(%pa: ptr<host>, %pb: ptr<host>, %pc: ptr<host>, %pi: ptr<host>, %pout: ptr<host>) -> f32 [cc(c), export] {
        \\entry:
        \\    %va = load.vec<4, f32> %pa [align(16)]
        \\    %vb = load.vec<4, f32> %pb [align(16)]
        \\    %vc = load.vec<4, f32> %pc [align(16)]
        \\    %vi = load.vec<4, i32> %pi [align(16)]
        \\    %vf = sitofp.vec<4, f32> %vi
        \\    %fma_v = fma %va, %vb, %vc
        \\    %sq = fsqrt %vf
        \\    %comb = fadd %fma_v, %sq
        \\    %neg = fneg %comb
        \\    %ab = fabs %neg
        \\    store %pout, %ab [align(16)]
        \\    %red = reduce.fadd %ab
        \\    ret %red
        \\}
        \\
        \\func @neon_f64_kernel(%pa: ptr<host>, %pb: ptr<host>, %pc: ptr<host>) -> f64 [cc(c), export] {
        \\entry:
        \\    %va = load.vec<2, f64> %pa [align(16)]
        \\    %vb = load.vec<2, f64> %pb [align(16)]
        \\    %vc = load.vec<2, f64> %pc [align(16)]
        \\    %f = fma %va, %vb, %vc
        \\    %r = reduce.fadd %f
        \\    ret %r
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    // Cross-emit Mach-O (macOS) and ELF64 (aarch64-linux) and verify NEON mnemonics on macOS objdump.
    const linux_obj = try compileModuleToObjectWithFeatures(
        std.testing.allocator,
        target_mod.Target.aarch64_linux,
        features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_linux),
        &mod,
    );
    defer std.testing.allocator.free(linux_obj);
    try std.testing.expect(linux_obj.len > 64);

    if (builtin.os.tag == .macos and builtin.cpu.arch == .aarch64) {
        // Run interpreter baseline for @neon_v0_abi.
        const a_lanes = [_]interp.RuntimeValue{
            .{ .i32_val = 2 }, .{ .i32_val = 4 }, .{ .i32_val = 6 }, .{ .i32_val = 8 },
        };
        const b_lanes = [_]interp.RuntimeValue{
            .{ .i32_val = 1 }, .{ .i32_val = 3 }, .{ .i32_val = 5 }, .{ .i32_val = 7 },
        };
        const memory_mod = @import("../interp/memory.zig");
        const host_fn: interp.HostFn = struct {
            fn cb(_: ?*anyopaque, _: *memory_mod.AbstractMemory, args: []const interp.RuntimeValue, out: []interp.RuntimeValue) interp.HostCallResult {
                out[0] = .{ .i64_val = args[0].i64_val + 6 };
                return .ok;
            }
        }.cb;
        var interp_v0 = try interp.runFunction(std.testing.allocator, &mod, "neon_v0_abi", &.{
            .{ .vec_val = .{ .elem_ty = types.TypePool.i32_id, .lanes = &a_lanes } },
            .{ .vec_val = .{ .elem_ty = types.TypePool.i32_id, .lanes = &b_lanes } },
        }, .{ .target = target_mod.Target.aarch64_macos, .host_imports = &.{.{ .name = "c_clobber", .func = host_fn }} });
        defer interp_v0.deinit();
        const expected_v0 = interp_v0.status.returned[0].vec_val.lanes;

        const mac_obj = try compileModuleToObjectWithFeatures(
            std.testing.allocator,
            target_mod.Target.aarch64_macos,
            features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos),
            &mod,
        );
        defer std.testing.allocator.free(mac_obj);

        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "neon_mod.o", .data = mac_obj });

        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-d", "neon_mod.o" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "fmla") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "fsqrt") != null);

        const c_src = try std.fmt.allocPrint(std.testing.allocator,
            \\#include <arm_neon.h>
            \\#include <stdint.h>
            \\#include <string.h>
            \\#include <signal.h>
            \\#include <sys/wait.h>
            \\#include <unistd.h>
            \\
            \\int64_t c_clobber(int64_t x) {{ return x + 6; }}
            \\extern int32x4_t neon_v0_abi(int32x4_t a, int32x4_t b);
            \\extern int32_t neon_i32_kernel(const int32_t *pa, const int32_t *pb, int32_t *pout, int32_t dyn_idx);
            \\extern float neon_f32_kernel(const float *pa, const float *pb, const float *pc, const int32_t *pi, float *pout);
            \\extern double neon_f64_kernel(const double *pa, const double *pb, const double *pc);
            \\
            \\int main(void) {{
            \\    int32x4_t va = {{2, 4, 6, 8}};
            \\    int32x4_t vb = {{1, 3, 5, 7}};
            \\    int32x4_t vo = neon_v0_abi(va, vb);
            \\    int32_t got_v0[4];
            \\    vst1q_s32(got_v0, vo);
            \\    if (got_v0[0] != {d} || got_v0[1] != {d} || got_v0[2] != {d} || got_v0[3] != {d}) return 1;
            \\
            \\    int32_t ia[4] = {{10, 20, 30, 40}};
            \\    int32_t ib[4] = {{1, 2, 3, 4}};
            \\    int32_t iout[4] = {{0}};
            \\    // sum=[11,22,33,44], sh=[10,22,30,44], insert 99@1 -> [10,99,30,44]; idx2=30, sum=183 -> 213
            \\    int32_t ik = neon_i32_kernel(ia, ib, iout, 2);
            \\    if (ik != 213 || iout[0] != 10 || iout[1] != 99 || iout[2] != 30 || iout[3] != 44) return 2;
            \\
            \\    float fa[4] = {{1.5f, 2.0f, -3.0f, 4.0f}};
            \\    float fb[4] = {{2.0f, 3.0f, 4.0f, -0.5f}};
            \\    float fc[4] = {{1.0f, 1.0f, 2.0f, 5.0f}};
            \\    int32_t ii[4] = {{1, 4, 9, 16}};
            \\    float fout[4] = {{0}};
            \\    // |fma+sqrt| = [|4+1|=5, |7+2|=9, |-10+3|=7, |3+4|=7] -> sum = 28.0f
            \\    float f32r = neon_f32_kernel(fa, fb, fc, ii, fout);
            \\    if (f32r != 28.0f || fout[0] != 5.0f || fout[1] != 9.0f || fout[2] != 7.0f || fout[3] != 7.0f) return 3;
            \\
            \\    double da[2] = {{1e15, -1e15}};
            \\    double db[2] = {{1.0, 1.0}};
            \\    double dc[2] = {{0.0, 1.0}};
            \\    double f64r = neon_f64_kernel(da, db, dc);
            \\    if (f64r != 1.0) return 4;
            \\
            \\    pid_t pid = fork();
            \\    if (pid == 0) {{
            \\        volatile int32_t bad = neon_i32_kernel(ia, ib, iout, -1);
            \\        (void)bad;
            \\        _exit(0);
            \\    }}
            \\    int st = 0;
            \\    waitpid(pid, &st, 0);
            \\    if (!WIFSIGNALED(st) || WTERMSIG(st) != SIGTRAP) return 5;
            \\    return 0;
            \\}}
        , .{
            @as(i32, @bitCast(expected_v0[0].i32_val)),
            @as(i32, @bitCast(expected_v0[1].i32_val)),
            @as(i32, @bitCast(expected_v0[2].i32_val)),
            @as(i32, @bitCast(expected_v0[3].i32_val)),
        });
        defer std.testing.allocator.free(c_src);
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver.c", .data = c_src });

        const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/cc", "driver.c", "neon_mod.o", "-o", "neon_bin" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(cc_res.stdout);
        defer std.testing.allocator.free(cc_res.stderr);
        try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

        const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{"./neon_bin"},
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(run_res.stdout);
        defer std.testing.allocator.free(run_res.stderr);
        try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
    }
}

test "x86-64 SSE2/AVX2/FMA feature gating, VEX+vzeroupper emission, and 4-target SIMD object matrix" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const wide_src =
        \\hir 0.1
        \\module @x64_simd_wide requires [simd]
        \\
        \\func @vec_256(%pa: ptr<host>, %pb: ptr<host>, %pout: ptr<host>, %pi: ptr<host>, %pio: ptr<host>) -> f32 [cc(c), export] {
        \\entry:
        \\    %va = load.vec<8, f32> %pa [align(32)]
        \\    %vb = load.vec<8, f32> %pb [align(32)]
        \\    %vc = fadd %va, %vb
        \\    %vd = fmul %vc, %va
        \\    store %pout, %vd [align(32)]
        \\    %ia = load.vec<8, i32> %pi [align(32)]
        \\    %ib = add %ia, %ia
        \\    %ic = mul %ib, %ia
        \\    store %pio, %ic [align(32)]
        \\    %s = reduce.fadd %vd
        \\    ret %s
        \\}
    ;

    const fma_src =
        \\hir 0.1
        \\module @x64_simd_fma requires [simd]
        \\func @fma_256(%pa: ptr<host>, %pb: ptr<host>, %pc: ptr<host>, %pout: ptr<host>) -> void [cc(c), export] {
        \\entry:
        \\    %va = load.vec<8, f32> %pa [align(32)]
        \\    %vb = load.vec<8, f32> %pb [align(32)]
        \\    %vc = load.vec<8, f32> %pc [align(32)]
        \\    %r = fma %va, %vb, %vc
        \\    store %pout, %r [align(32)]
        \\    ret
        \\}
    ;

    const win_byval_src =
        \\hir 0.1
        \\module @win_byval requires [simd]
        \\func @bad(%v: vec<4, i32>) -> i32 [cc(c), export] {
        \\entry:
        \\    %r = extractlane %v, 0
        \\    ret %r
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod_wide = try parser.parse(&ctx, wide_src, &diags);
    defer mod_wide.deinit();
    try verifier.verify(&mod_wide, &diags, .{});

    var mod_fma = try parser.parse(&ctx, fma_src, &diags);
    defer mod_fma.deinit();
    try verifier.verify(&mod_fma, &diags, .{});

    var mod_win = try parser.parse(&ctx, win_byval_src, &diags);
    defer mod_win.deinit();
    try verifier.verify(&mod_win, &diags, .{});

    const sse2 = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux);
    const v3 = try features_mod.parseCpuAndFeatures(target_mod.Target.x86_64_linux, "x86-64-v3", null);
    const v3_win = try features_mod.parseCpuAndFeatures(target_mod.Target.x86_64_windows, "x86-64-v3", null);

    // 1. Baseline SSE2 splits vec<8, *> into 128-bit SSE2 halves cleanly, without VEX/vzeroupper.
    var ef_sse2 = try x64_codegen.compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, sse2.x86_64, &mod_wide, &mod_wide.functions.items[0]);
    defer ef_sse2.deinit();
    const vzeroupper_bytes = [_]u8{ 0xc5, 0xf8, 0x77 };
    try std.testing.expect(std.mem.indexOf(u8, ef_sse2.code, &vzeroupper_bytes) == null);

    // 2. Vector FMA rejected when !features.fma, allowed when x86-64-v3 (+fma).
    try std.testing.expectError(
        error.UnsupportedInstruction,
        compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_linux, sse2, &mod_fma),
    );

    const obj_v3_elf = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_linux, v3, &mod_fma);
    defer std.testing.allocator.free(obj_v3_elf);
    try std.testing.expect(obj_v3_elf.len > 64);

    const obj_v3_coff = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_windows, v3_win, &mod_fma);
    defer std.testing.allocator.free(obj_v3_coff);
    try std.testing.expect(obj_v3_coff.len > 64);

    var ef_v3 = try x64_codegen.compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, v3.x86_64, &mod_fma, &mod_fma.functions.items[0]);
    defer ef_v3.deinit();
    try std.testing.expect(std.mem.indexOf(u8, ef_v3.code, &vzeroupper_bytes) != null);

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "fma_v3.o", .data = obj_v3_elf });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-d", "fma_v3.o" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "vfmadd213ps") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "vzeroupper") != null);
    }

    // 3. Win64 rejects by-value 128-bit vector cc(c) signature while SysV ELF64 accepts it.
    try std.testing.expectError(
        error.UnsupportedAbiSignature,
        compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_windows, features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_windows), &mod_win),
    );
    const obj_sysv_byval = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_linux, sse2, &mod_win);
    defer std.testing.allocator.free(obj_sysv_byval);
    try std.testing.expect(obj_sysv_byval.len > 64);
}

test "V03 i128, f16/bf16 conversions, strict f64 FMA/math, native Mach-O execution, and cross-target rejection" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const math_helpers = @import("../target/math_helpers.zig");

    const v03_src =
        \\hir 0.1
        \\module @v03_native
        \\
        \\func @i128_arith(%out_sum: ptr<host>, %out_sub: ptr<host>, %out_sext: ptr<host>, %pa: ptr<host>, %pb: ptr<host>, %seed: i32) -> i32 [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %b = load.i128 %pb [align(16)]
        \\    %sum = add %a, %b
        \\    %sub = sub %a, %b
        \\    %bx = xor %sum, %b
        \\    %sx = sext.i128 %seed
        \\    store %out_sum, %bx [align(16)]
        \\    store %out_sub, %sub [align(16)]
        \\    store %out_sext, %sx [align(16)]
        \\    %gt = icmp.sgt %sum, %sub
        \\    %r = booltoint.i32 %gt
        \\    ret %r
        \\}
        \\
        \\func @f16_roundtrip(%h_bits: i16) -> i16 [cc(c), export] {
        \\entry:
        \\    %h = bitcast.f16 %h_bits
        \\    %d = fpext.f64 %h
        \\    %h2 = fptrunc.f16 %d
        \\    %out = bitcast.i16 %h2
        \\    ret %out
        \\}
        \\
        \\func @bf16_from_f64_bits(%d: f64) -> i16 [cc(c), export] {
        \\entry:
        \\    %bf = fptrunc.bf16 %d
        \\    %bits = bitcast.i16 %bf
        \\    ret %bits
        \\}
        \\
        \\func @half_to_bf16_bits(%h_bits: i16) -> i16 [cc(c), export] {
        \\entry:
        \\    %h = bitcast.f16 %h_bits
        \\    %bf = fpconvert.bf16 %h
        \\    %neg = fneg %bf
        \\    %bits = bitcast.i16 %neg
        \\    ret %bits
        \\}
        \\
        \\func @f64_fma_only(%x: f64, %y: f64, %z: f64) -> f64 [cc(c), export] {
        \\entry:
        \\    %f = fma %x, %y, %z
        \\    ret %f
        \\}
        \\
        \\func @f64_strict_math_and_bits(%x: f64, %y: f64, %z: f64, %u: i64) -> f64 [cc(c), export] {
        \\entry:
        \\    %f = fma %x, %y, %z
        \\    %lz = clz %u
        \\    %pop = popcnt %u
        \\    %rev = bitrev %lz
        \\    %mix = add %lz, %pop
        \\    %nz = icmp.ne %rev, 0
        \\    %sel = select %nz, %mix, 0
        \\    %sf = sitofp.f64 %sel
        \\    %r = froundeven %f
        \\    %res = fadd %r, %sf
        \\    ret %res
        \\}
    ;

    const x64_portable_src =
        \\hir 0.1
        \\module @v03_x64
        \\func @i128_and_bf16(%pout: ptr<host>, %pa: ptr<host>, %pb: ptr<host>, %bf_bits: i16) -> i16 [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %b = load.i128 %pb [align(16)]
        \\    %sum = add %a, %b
        \\    store %pout, %sum [align(16)]
        \\    %bf = bitcast.bf16 %bf_bits
        \\    %f = fpext.f32 %bf
        \\    %neg = fneg %f
        \\    %back = fptrunc.bf16 %neg
        \\    %out = bitcast.i16 %back
        \\    ret %out
        \\}
        \\func @scalar_fma(%x: f64, %y: f64, %z: f64) -> f64 [cc(c), export] {
        \\entry:
        \\    %r = fma %x, %y, %z
        \\    ret %r
        \\}
    ;

    const reserved_f128_src =
        \\hir 0.1
        \\module @bad_f128
        \\func @bad(%p: ptr<host>) -> void [cc(c), export] {
        \\entry:
        \\    %v = load.f128 %p [align(16)]
        \\    ret
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod_v03 = try parser.parse(&ctx, v03_src, &diags);
    defer mod_v03.deinit();
    try verifier.verify(&mod_v03, &diags, .{});

    var mod_x64 = try parser.parse(&ctx, x64_portable_src, &diags);
    defer mod_x64.deinit();
    try verifier.verify(&mod_x64, &diags, .{});

    var mod_f128 = try parser.parse(&ctx, reserved_f128_src, &diags);
    defer mod_f128.deinit();
    try verifier.verify(&mod_f128, &diags, .{});

    // Negative rejections: f128 rejected on all targets; scalar fma rejected on baseline SSE2 without +fma.
    try std.testing.expectError(
        error.UnsupportedInstruction,
        compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.aarch64_macos, features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos), &mod_f128),
    );
    try std.testing.expectError(
        error.UnsupportedInstruction,
        compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_linux, features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux), &mod_x64),
    );

    // Cross-target x86-64 ELF64 & Win64 COFF object generation with x86-64-v3 (+fma).
    const v3_linux = try features_mod.parseCpuAndFeatures(target_mod.Target.x86_64_linux, "x86-64-v3", null);
    const v3_win = try features_mod.parseCpuAndFeatures(target_mod.Target.x86_64_windows, "x86-64-v3", null);
    const elf_obj = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_linux, v3_linux, &mod_x64);
    defer std.testing.allocator.free(elf_obj);
    try std.testing.expect(elf_obj.len > 64);

    const coff_obj = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_windows, v3_win, &mod_x64);
    defer std.testing.allocator.free(coff_obj);
    try std.testing.expect(coff_obj.len > 64);

    var ef_fma = try x64_codegen.compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, v3_linux.x86_64, &mod_x64, &mod_x64.functions.items[1]);
    defer ef_fma.deinit();
    try std.testing.expect(ef_fma.code.len > 8);

    // Real native Apple Silicon execution & differential check against reference interpreter / math_helpers.
    if (builtin.os.tag == .macos and builtin.cpu.arch == .aarch64) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();

        const obj_mac = try compileModuleToObjectWithFeatures(
            std.testing.allocator,
            target_mod.Target.aarch64_macos,
            features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos),
            &mod_v03,
        );
        defer std.testing.allocator.free(obj_mac);
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "v03_mod.o", .data = obj_mac });

        // Reference midpoint value proving NO double-rounding on f64 -> bf16 (matches math_helpers.f64BitsToBf16).
        const bf_mid: f64 = 1.0 + std.math.ldexp(@as(f64, 1.0), -7) + std.math.ldexp(@as(f64, 1.0), -8);
        const bf_just_below: u64 = @as(u64, @bitCast(bf_mid)) - 1;
        const exp_below = math_helpers.f64BitsToBf16(bf_just_below);
        const exp_mid = math_helpers.f64BitsToBf16(@bitCast(bf_mid));
        try std.testing.expectEqual(@as(u16, 0x3f81), exp_below);
        try std.testing.expectEqual(@as(u16, 0x3f82), exp_mid);

        // Differential check of @f64_strict_math_and_bits against interpreter.
        const px: f64 = 1.0 + std.math.ldexp(@as(f64, 1.0), -30);
        const py: f64 = 1.0 - std.math.ldexp(@as(f64, 1.0), -30);
        var iv_fma = try interp.runFunction(std.testing.allocator, &mod_v03, "f64_fma_only", &.{
            .{ .f64_bits = @bitCast(px) },
            .{ .f64_bits = @bitCast(py) },
            .{ .f64_bits = @bitCast(@as(f64, -1.0)) },
        }, .{ .target = target_mod.Target.aarch64_macos });
        defer iv_fma.deinit();
        const fma_cancel_only: u64 = iv_fma.status.returned[0].f64_bits;
        try std.testing.expectEqual(@as(u64, @bitCast(-std.math.ldexp(@as(f64, 1.0), -60))), fma_cancel_only);

        var iv = try interp.runFunction(std.testing.allocator, &mod_v03, "f64_strict_math_and_bits", &.{
            .{ .f64_bits = @bitCast(px) },
            .{ .f64_bits = @bitCast(py) },
            .{ .f64_bits = @bitCast(@as(f64, -1.0)) },
            .{ .i64_val = 0x00f0_0000_0000_0007 },
        }, .{ .target = target_mod.Target.aarch64_macos });
        defer iv.deinit();
        const exp_f64_bits = iv.status.returned[0].f64_bits;

        const c_src = try std.fmt.allocPrint(std.testing.allocator,
            \\#include <stdint.h>
            \\#include <string.h>
            \\extern int32_t i128_arith(__int128* out_sum, __int128* out_sub, __int128* out_sext, const __int128* pa, const __int128* pb, int32_t seed);
            \\extern uint16_t f16_roundtrip(uint16_t h_bits);
            \\extern uint16_t bf16_from_f64_bits(double d);
            \\extern uint16_t half_to_bf16_bits(uint16_t h_bits);
            \\extern double f64_fma_only(double x, double y, double z);
            \\extern double f64_strict_math_and_bits(double x, double y, double z, uint64_t u);
            \\
            \\int main(void) {{
            \\    __int128 a = (((__int128)1) << 64) - 5;
            \\    __int128 b = 12;
            \\    __int128 out_sum = 0, out_sub = 0, out_sext = 0;
            \\    int32_t gt = i128_arith(&out_sum, &out_sub, &out_sext, &a, &b, -9);
            \\    if (gt != 1) return 1;
            \\    if (out_sum != ((a + b) ^ b)) return 2;
            \\    if (out_sub != (a - b)) return 3;
            \\    if (out_sext != (__int128)-9) return 4;
            \\
            \\    // f16 subnormal, -0.0, max finite, NaN canonicalization round-trip
            \\    uint16_t h_cases[4] = {{ 0x0001, 0x8000, 0x7bff, 0x7e23 }};
            \\    uint16_t h_exp[4]   = {{ 0x0001, 0x8000, 0x7bff, 0x7e00 }};
            \\    for (int i = 0; i < 4; ++i) {{
            \\        if (f16_roundtrip(h_cases[i]) != h_exp[i]) return 10 + i;
            \\    }}
            \\
            \\    // f64 -> bf16 direct single-rounding check
            \\    uint64_t b1_u = 0x{x:0>16}ULL;
            \\    double b1;
            \\    memcpy(&b1, &b1_u, 8);
            \\    if (bf16_from_f64_bits(b1) != {d}) return 20;
            \\    uint64_t b2_u = 0x{x:0>16}ULL;
            \\    double b2;
            \\    memcpy(&b2, &b2_u, 8);
            \\    if (bf16_from_f64_bits(b2) != {d}) return 21;
            \\    // subnormal bf16 exact RNE & -0.0 & NaN
            \\    if (bf16_from_f64_bits(-0.0) != 0x8000) return 22;
            \\    if (bf16_from_f64_bits(__builtin_nan("")) != 0x7fc0) return 23;
            \\
            \\    // f16 1.5 (0x3e00) -> bf16 1.5 (0x3fc0) -> fneg (0xbfc0)
            \\    if (half_to_bf16_bits(0x3e00) != 0xbfc0) return 30;
            \\
            \\    // strict f64 FMA + clz/popcnt/bitrev match interpreter
            \\    uint64_t xu = 0x{x:0>16}ULL, yu = 0x{x:0>16}ULL;
            \\    double xd, yd;
            \\    memcpy(&xd, &xu, 8);
            \\    memcpy(&yd, &yu, 8);
            \\    double rf = f64_strict_math_and_bits(xd, yd, -1.0, 0x00f0000000000007ULL);
            \\    double raw_fma = f64_fma_only(xd, yd, -1.0);
            \\    uint64_t rf_u = 0, fma_u = 0;
            \\    memcpy(&rf_u, &rf, 8);
            \\    memcpy(&fma_u, &raw_fma, 8);
            \\    if (rf_u != 0x{x:0>16}ULL) return 40;
            \\    if (fma_u != 0x{x:0>16}ULL) return 41;
            \\    return 0;
            \\}}
        , .{
            bf_just_below,
            exp_below,
            @as(u64, @bitCast(bf_mid)),
            exp_mid,
            @as(u64, @bitCast(px)),
            @as(u64, @bitCast(py)),
            exp_f64_bits,
            fma_cancel_only,
        });
        defer std.testing.allocator.free(c_src);
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver_v03.c", .data = c_src });

        const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/cc", "driver_v03.c", "v03_mod.o", "-o", "v03_bin" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(cc_res.stdout);
        defer std.testing.allocator.free(cc_res.stderr);
        try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

        const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{"./v03_bin"},
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(run_res.stdout);
        defer std.testing.allocator.free(run_res.stderr);
        try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
    }
}

test "V04 atomics, memory orderings, cross-target emission, and native Apple Silicon pthread concurrent litmus tests" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");

    // Shared with `zig build xcheck` for execution on x86-64 and AArch64 Linux hosts.
    const v04_src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/atomics_litmus.hir", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(v04_src);

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    // 1. Verify and compile for x86-64 ELF64 (Linux) & COFF (Windows).
    var mod_x64 = try parser.parse(&ctx, v04_src, &diags);
    defer mod_x64.deinit();
    try verifier.verify(&mod_x64, &diags, .{});

    const linux_feats = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux);
    const win_feats = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_windows);
    const elf_obj = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_linux, linux_feats, &mod_x64);
    defer std.testing.allocator.free(elf_obj);
    try std.testing.expect(elf_obj.len > 128);

    const coff_obj = try compileModuleToObjectWithFeatures(std.testing.allocator, target_mod.Target.x86_64_windows, win_feats, &mod_x64);
    defer std.testing.allocator.free(coff_obj);
    try std.testing.expect(coff_obj.len > 128);

    if (builtin.os.tag == .macos) {
        var tmp_od = std.testing.tmpDir(.{});
        defer tmp_od.cleanup();
        try tmp_od.dir.writeFile(std.testing.io, .{ .sub_path = "v04_x64.o", .data = elf_obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-d", "v04_x64.o" },
            .cwd = .{ .dir = tmp_od.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "mfence") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "xchg") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "xadd") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "cmpxchg") != null);
    }

    // 2. Native Apple Silicon Mach-O compilation at BOTH O0 and O2-scalar + real multi-threaded pthread litmus execution.
    if (builtin.os.tag == .macos and builtin.cpu.arch == .aarch64) {
        const c_driver = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/atomics_litmus_driver.c", std.testing.allocator, .limited(1 << 20));
        defer std.testing.allocator.free(c_driver);

        for ([_]u8{ 0, 2 }) |opt_lvl| {
            var tmp = std.testing.tmpDir(.{});
            defer tmp.cleanup();

            var mod_mac = try parser.parse(&ctx, v04_src, &diags);
            defer mod_mac.deinit();
            try verifier.verify(&mod_mac, &diags, .{});

            if (opt_lvl >= 2) {
                _ = try pipeline.run(std.testing.allocator, &mod_mac, target_mod.Target.aarch64_macos, .o2, null);
            }

            const obj_mac = try compileModuleToObjectWithOptions(
                std.testing.allocator,
                target_mod.Target.aarch64_macos,
                features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos),
                &mod_mac,
                .{ .opt_level = opt_lvl },
            );
            defer std.testing.allocator.free(obj_mac);

            try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "v04_mod.o", .data = obj_mac });
            try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "litmus_v04.c", .data = c_driver });

            const cc_res = try std.process.run(std.testing.allocator, std.testing.io, .{
                .argv = &.{ "/usr/bin/cc", "-std=c11", "-O2", "-pthread", "litmus_v04.c", "v04_mod.o", "-o", "litmus_v04" },
                .cwd = .{ .dir = tmp.dir },
            });
            defer std.testing.allocator.free(cc_res.stdout);
            defer std.testing.allocator.free(cc_res.stderr);
            try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

            const run_res = try std.process.run(std.testing.allocator, std.testing.io, .{
                .argv = &.{"./litmus_v04"},
                .cwd = .{ .dir = tmp.dir },
            });
            defer std.testing.allocator.free(run_res.stdout);
            defer std.testing.allocator.free(run_res.stderr);
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
        }
    }
}

test "V05/V06 vectorizer and O1/O2/O3/Os/Oz pipelines: native Apple Silicon execution vs interpreter and x86-64 cross-emission" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const budget_mod = @import("../opt/budget.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const vectorize = @import("../opt/vectorize.zig");
    const alloc = std.testing.allocator;

    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    const mac = target_mod.Target.aarch64_macos;
    const mac_feat = features_mod.TargetFeatures.baselineFor(mac);

    // Variant A: vectorizer only. Variant B: `o2-scalar` pipeline (inlining, LICM, IV simplify,
    // e-graph) followed by the vectorizer, so vector loops are formed on inlined, guard-free code.
    var mod_a = try parser.parse(&ctx, vectorize.fixture_src, &diags);
    defer mod_a.deinit();
    try verifier.verify(&mod_a, &diags, .{});
    var budget_a = budget_mod.WorkBudget.forOptLevel(2);
    const stats_a = try vectorize.run(alloc, &mod_a, mac, mac_feat, .{}, &budget_a, null);
    try std.testing.expectEqual(@as(u32, 5), stats_a.loops_vectorized);
    try std.testing.expectEqual(@as(u32, 1), stats_a.slp_groups);

    // Full pipelines: O2/O3 vectorize loops (incl. copies inlined into the stack-allocating
    // drivers) and SLP; Os/Oz keep SLP but never duplicate loops; O1 never vectorizes.
    const levels = [_]pipeline.OptLevel{ .o1, .o2, .o3, .os, .oz };
    var level_mods: [levels.len]module_mod.Module = undefined;
    var n_level_mods: usize = 0;
    defer for (level_mods[0..n_level_mods]) |*m| m.deinit();
    for (levels) |lvl| {
        level_mods[n_level_mods] = try parser.parse(&ctx, vectorize.fixture_src, &diags);
        n_level_mods += 1;
        const m = &level_mods[n_level_mods - 1];
        try verifier.verify(m, &diags, .{});
        const pm = try pipeline.runWithFeatures(alloc, m, mac, mac_feat, lvl, null);
        switch (lvl) {
            .o2, .o3 => {
                try std.testing.expect(pm.loops_vectorized >= 6);
                try std.testing.expect(m.requires_simd);
            },
            .os, .oz => {
                try std.testing.expectEqual(@as(u32, 0), pm.loops_vectorized);
                try std.testing.expect(pm.slp_groups >= 1);
            },
            else => {
                try std.testing.expectEqual(@as(u32, 0), pm.loops_vectorized + pm.slp_groups);
                try std.testing.expect(!m.requires_simd);
            },
        }
    }

    // x86-64 SysV ELF64 and Win64 COFF emission of vectorized code (SSE2 baseline).
    for ([_]target_mod.Target{ target_mod.Target.x86_64_linux, target_mod.Target.x86_64_windows }) |xt| {
        var mod_x = try parser.parse(&ctx, vectorize.fixture_src, &diags);
        defer mod_x.deinit();
        try verifier.verify(&mod_x, &diags, .{});
        var budget_x = budget_mod.WorkBudget.forOptLevel(2);
        const sx = try vectorize.run(alloc, &mod_x, xt, features_mod.TargetFeatures.baselineFor(xt), .{}, &budget_x, null);
        try std.testing.expectEqual(@as(u32, 5), sx.loops_vectorized);
        const x_obj = try compileModuleToObjectWithFeatures(alloc, xt, features_mod.TargetFeatures.baselineFor(xt), &mod_x);
        defer alloc.free(x_obj);
        if (builtin.os.tag == .macos) {
            var tmp = std.testing.tmpDir(.{});
            defer tmp.cleanup();
            try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "v05_x64.o", .data = x_obj });
            const od = try std.process.run(alloc, std.testing.io, .{
                .argv = &.{ "/usr/bin/objdump", "-d", "v05_x64.o" },
                .cwd = .{ .dir = tmp.dir },
            });
            defer alloc.free(od.stdout);
            defer alloc.free(od.stderr);
            try std.testing.expect(od.term == .exited and od.term.exited == 0);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, "paddd") != null);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, "psubd") != null);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, "mulps") != null);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, "divps") != null);
        }
    }

    if (!(builtin.os.tag == .macos and builtin.cpu.arch == .aarch64)) return;

    // Interpreter reference on the untouched module, embedded in a C driver.
    const c_src = try xcheck.vectorFixtureDriverC(alloc, mac);
    defer alloc.free(c_src);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver.c", .data = c_src });

    const Variant = struct { mod: *module_mod.Module, opt: u8, obj: []const u8, exe: []const u8, vector_loops: bool };
    const variants = [_]Variant{
        .{ .mod = &mod_a, .opt = 2, .obj = "v05_a.o", .exe = "v05_a", .vector_loops = true },
        .{ .mod = &level_mods[0], .opt = 1, .obj = "v06_o1.o", .exe = "v06_o1", .vector_loops = false },
        .{ .mod = &level_mods[1], .opt = 2, .obj = "v06_o2.o", .exe = "v06_o2", .vector_loops = true },
        .{ .mod = &level_mods[2], .opt = 3, .obj = "v06_o3.o", .exe = "v06_o3", .vector_loops = true },
        .{ .mod = &level_mods[3], .opt = 4, .obj = "v06_os.o", .exe = "v06_os", .vector_loops = false },
        .{ .mod = &level_mods[4], .opt = 5, .obj = "v06_oz.o", .exe = "v06_oz", .vector_loops = false },
    };
    for (variants) |v| {
        const obj = try compileModuleToObjectWithOptions(alloc, mac, mac_feat, v.mod, .{ .opt_level = v.opt });
        defer alloc.free(obj);
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = v.obj, .data = obj });

        const od = try std.process.run(alloc, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-d", v.obj },
            .cwd = .{ .dir = tmp.dir },
        });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        if (v.vector_loops) {
            // Actual NEON vector code, not scalar fallback.
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, ".4s") != null);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, "addv") != null);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, ".16b") != null);
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, ".2d") != null);
        } else if (v.opt <= 1) {
            try std.testing.expect(std.mem.indexOf(u8, od.stdout, "addv") == null);
        }

        const cc_res = try std.process.run(alloc, std.testing.io, .{
            .argv = &.{ "/usr/bin/cc", "driver.c", v.obj, "-o", v.exe },
            .cwd = .{ .dir = tmp.dir },
        });
        defer alloc.free(cc_res.stdout);
        defer alloc.free(cc_res.stderr);
        if (!(cc_res.term == .exited and cc_res.term.exited == 0)) std.debug.print("cc stderr: {s}\n", .{cc_res.stderr});
        try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);

        const exe_path = try std.fmt.allocPrint(alloc, "./{s}", .{v.exe});
        defer alloc.free(exe_path);
        const run_res = try std.process.run(alloc, std.testing.io, .{
            .argv = &.{exe_path},
            .cwd = .{ .dir = tmp.dir },
        });
        defer alloc.free(run_res.stdout);
        defer alloc.free(run_res.stderr);
        if (!(run_res.term == .exited and run_res.term.exited == 0)) std.debug.print("{s}: {s}\n", .{ v.exe, run_res.stdout });
        try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
    }
}

test "M05 HIR §5.2 NaN canonicalization: native Apple Silicon oracle at O0/O2, x86-64 SSE lowering and SSE4.1 rounding gate" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/nan_canon.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/nan_canon_driver.c", alloc, .limited(1 << 20));
    defer alloc.free(driver);

    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    // x86-64: SSE4.1 profile lowers everything; NaN lanes are fixed with cmpunordps + blend and
    // scalars with ucomis/jnp. Baseline (SSE2) rejects exact rounding instead of miscompiling.
    const x64 = target_mod.Target.x86_64_linux;
    {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        try std.testing.expectError(error.UnsupportedInstruction, compileModuleToObjectWithOptions(alloc, x64, features_mod.TargetFeatures.baselineFor(x64), &m, .{}));
        const v2 = try features_mod.parseCpuAndFeatures(x64, "x86-64-v2", null);
        _ = try pipeline.runWithFeatures(alloc, &m, x64, v2, .o2, null);
        const obj = try compileModuleToObjectWithOptions(alloc, x64, v2, &m, .{ .opt_level = 2 });
        defer alloc.free(obj);
        try std.testing.expect(obj.len > 128);
        // Disassembly needs a multi-arch objdump: Apple's LLVM objdump (as in the V04 test); GNU
        // binutils on non-x86 hosts and Windows runners cannot decode x86-64.
        if (builtin.os.tag != .macos) return;
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(io, .{ .sub_path = "x.o", .data = obj });
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "x.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "cmpunordps") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "cmpunordpd") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "pandn") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "roundss") != null);
    }

    if (!(builtin.os.tag == .macos and builtin.cpu.arch == .aarch64)) return;
    const mac = target_mod.Target.aarch64_macos;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]pipeline.OptLevel{ .o0, .o2 }) |lvl| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(mac);
        _ = try pipeline.runWithFeatures(alloc, &m, mac, feats, lvl, null);
        const obj = try compileModuleToObjectWithOptions(alloc, mac, feats, &m, .{ .opt_level = @backingInt(lvl) });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "nan.o", .data = obj });
        const cc = try std.process.run(alloc, io, .{
            .argv = &.{ "/usr/bin/cc", "-std=c11", "-O0", "-ffp-contract=off", "driver.c", "nan.o", "-o", "nan_bin" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer alloc.free(cc.stdout);
        defer alloc.free(cc.stderr);
        if (!(cc.term == .exited and cc.term.exited == 0)) std.debug.print("cc stderr: {s}\n", .{cc.stderr});
        try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
        const run = try std.process.run(alloc, io, .{ .argv = &.{"./nan_bin"}, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(run.stdout);
        defer alloc.free(run.stderr);
        if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("{s}\n", .{run.stdout});
        try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
        try std.testing.expect(std.mem.indexOf(u8, run.stdout, ", 0 failures") != null);
    }
}

test "x86-64 MIR backend: register-allocated selection, no silent fallback, golden bytes" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const src =
        \\hir 0.1
        \\module @h04
        \\func @madd(%a: i64, %b: i64, %c: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %m = mul %a, %b
        \\    %s = add %m, %c
        \\    ret %s
        \\}
        \\func @vadd(%pa: ptr, %pb: ptr) -> i32 [cc(c), export] {
        \\entry:
        \\    %a = load.vec<8, i32> %pa
        \\    %b = load.vec<8, i32> %pb
        \\    %s = add %a, %b
        \\    %r = reduce.add %s
        \\    ret %r
        \\}
        \\func @f16add(%p: ptr<host>) -> void [cc(c), export] {
        \\entry:
        \\    %a = load.f16 %p
        \\    %s = fadd %a, %a
        \\    store %p, %s
        \\    ret
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const feats = features_mod.X86_64Features.baseline();
    var stats: X86MirStats = .{};
    var madd = try compileX86Function(std.testing.allocator, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[0], .{}, &stats);
    defer madd.deinit();
    // push rbp; mov rbp, rsp; mov rax, rdi; imul rax, rsi; add rax, rdx; pop rbp; ret
    // (objdump-verified; no stack slot is touched, unlike the stack-slot backend).
    try std.testing.expectEqualSlices(u8, &.{
        0x55, 0x48, 0x89, 0xe5, 0x48, 0x89, 0xf8, 0x48, 0x0f, 0xaf, 0xc6, 0x48, 0x01, 0xd0, 0x5d, 0xc3,
    }, madd.code);
    try std.testing.expectEqual(@as(u32, 1), stats.mir_functions);

    // 256-bit vectors are split into two xmm halves on SSE2 targets.
    var vadd = try compileX86Function(std.testing.allocator, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[1], .{}, &stats);
    defer vadd.deinit();
    try std.testing.expectEqual(@as(u32, 2), stats.mir_functions);

    // There is no silent fallback: an operation without a MIR lowering is rejected.
    try std.testing.expectError(error.UnsupportedInstruction, compileX86Function(std.testing.allocator, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[2], .{}, &stats));
    try std.testing.expectEqual(@as(u32, 0), stats.stack_functions);

    // Forcing the baseline backend compiles the scalar function with stack slots.
    var forced = try compileX86Function(std.testing.allocator, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[0], .{ .x86_stack_backend = true }, &stats);
    defer forced.deinit();
    try std.testing.expectEqual(@as(u32, 1), stats.stack_functions);
    try std.testing.expect(forced.code.len > madd.code.len);
}

/// Register-pressure fixture: 36 values stay live across saturating, checked and trapping
/// arithmetic, so the allocator spills their operands (H06 regression: AArch64 instruction temps
/// used to come from the 3-register reload scratch pool and exhausted it).
fn pressureFixture(alloc: std.mem.Allocator) ![]u8 {
    const n = 36;
    var aw: std.Io.Writer.Allocating = .init(alloc);
    errdefer aw.deinit();
    const w = &aw.writer;
    try w.writeAll("hir 0.1\nmodule @press\nfunc @press(%s: i32) -> i32 [cc(c), export] {\nentry:\n");
    for (0..n) |k| try w.print("    %v{d} = mul %s, {d}\n", .{ k, (0x9E3779B1 *% @as(u32, @intCast(k + 1))) & 0x7fffffff });
    for (0..n) |k| try w.print("    %w{d} = xor %v{d}, {d}\n", .{ k, k, (k * 0x01010101) & 0x7fffffff });
    const sat = [_][]const u8{ "add.saturating.s", "add.saturating.u", "sub.saturating.s", "sub.saturating.u", "mul.saturating.s", "mul.saturating.u" };
    var results: std.ArrayList([]const u8) = .empty;
    defer {
        for (results.items) |r| alloc.free(r);
        results.deinit(alloc);
    }
    for (0..n) |k| {
        try w.print("    %r{d} = {s} %v{d}, %w{d}\n", .{ k, sat[k % sat.len], k, (k * 7 + 3) % n });
        try results.append(alloc, try std.fmt.allocPrint(alloc, "%r{d}", .{k}));
    }
    const chk = [_][]const u8{ "add.checked.s", "sub.checked.u", "mul.checked.s" };
    var k: usize = 0;
    while (k < n) : (k += 3) {
        try w.print("    %c{d}, %f{d} = {s} %w{d}, %v{d}\n", .{ k, k, chk[(k / 3) % 3], k, (k + 5) % n });
        try w.print("    %one{d} = const.i32 1\n    %zero{d} = const.i32 0\n    %fz{d} = select %f{d}, %one{d}, %zero{d}\n", .{ k, k, k, k, k, k });
        try w.print("    %cc{d} = add %c{d}, %fz{d}\n", .{ k, k, k });
        try results.append(alloc, try std.fmt.allocPrint(alloc, "%cc{d}", .{k}));
    }
    const trp = [_][]const u8{ "add.trap.s", "mul.trap.u", "sub.trap.s", "add.trap.u" };
    k = 1;
    while (k < n) : (k += 4) {
        try w.print("    %m{d} = and %v{d}, 1023\n    %n{d} = and %w{d}, 1023\n", .{ k, k, k, (k + 9) % n });
        try w.print("    %t{d} = {s} %m{d}, %n{d}\n", .{ k, trp[(k / 4) % 4], k, k });
        try results.append(alloc, try std.fmt.allocPrint(alloc, "%t{d}", .{k}));
    }
    // Fold everything (all inputs stay live to here).
    var acc_buf: [16]u8 = undefined;
    var acc: []const u8 = "%v0";
    var i: usize = 0;
    const Fold = struct {
        fn one(wr: *std.Io.Writer, idx: *usize, cur: *[]const u8, buf: *[16]u8, x: []const u8) !void {
            try wr.print("    %a{d} = xor {s}, {s}\n    %b{d} = mul %a{d}, 31\n", .{ idx.*, cur.*, x, idx.*, idx.* });
            cur.* = try std.fmt.bufPrint(buf, "%b{d}", .{idx.*});
            idx.* += 1;
        }
    };
    var xbuf: [16]u8 = undefined;
    for (1..n) |j| try Fold.one(w, &i, &acc, &acc_buf, try std.fmt.bufPrint(&xbuf, "%v{d}", .{j}));
    for (0..n) |j| try Fold.one(w, &i, &acc, &acc_buf, try std.fmt.bufPrint(&xbuf, "%w{d}", .{j}));
    for (results.items) |r| try Fold.one(w, &i, &acc, &acc_buf, r);
    try w.print("    ret {s}\n}}\n", .{acc});
    return aw.toOwnedSlice();
}

test "H06 regression: AArch64 saturating/checked/trapping ops under register pressure take temps from the allocator, not the reload scratch pool" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;

    const src = try pressureFixture(alloc);
    defer alloc.free(src);
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const mac = target_mod.Target.aarch64_macos;
    const seeds = [_]i32{ 0, 1, -1, 12345, 0x7fffffff, std.math.minInt(i32), 0x10001, -77777 };

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var drv: std.Io.Writer.Allocating = .init(alloc);
    defer drv.deinit();
    try drv.writer.writeAll("#include <stdint.h>\n#include <stdio.h>\nextern int32_t press(int32_t);\nint main(void) {\n    int bad = 0;\n");
    for (seeds) |s| {
        const args = [_]interp.RuntimeValue{.{ .i32_val = @bitCast(s) }};
        var r = try interp.runFunction(alloc, &mod, "press", &args, .{ .target = mac });
        defer r.deinit();
        try std.testing.expect(r.status == .returned);
        const want: i32 = @bitCast(r.status.returned[0].i32_val);
        try drv.writer.print("    if (press((int32_t){d}) != (int32_t){d}) {{ printf(\"seed {d}\\n\"); bad = 1; }}\n", .{ s, want, s });
    }
    try drv.writer.writeAll("    return bad;\n}\n");
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver.c", .data = drv.written() });

    for ([_]u8{ 0, 1, 2, 3 }) |lvl| {
        for ([_]target_mod.Target{ target_mod.Target.aarch64_linux, mac }) |t| {
            const obj = try compileModuleToObjectWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{ .opt_level = lvl });
            defer alloc.free(obj);
            if (!(builtin.os.tag == .macos and builtin.cpu.arch == .aarch64) or t.os != .macos) continue;
            try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "press.o", .data = obj });
            const cc_res = try std.process.run(alloc, std.testing.io, .{ .argv = &.{ "/usr/bin/cc", "driver.c", "press.o", "-o", "press" }, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(cc_res.stdout);
            defer alloc.free(cc_res.stderr);
            try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);
            const run_res = try std.process.run(alloc, std.testing.io, .{ .argv = &.{"./press"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run_res.stdout);
            defer alloc.free(run_res.stderr);
            if (!(run_res.term == .exited and run_res.term.exited == 0)) std.debug.print("O{d}: {s}\n", .{ lvl, run_res.stdout });
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
        }
    }
}

/// Counted-loop kernels with the same shapes as `benchmarks/vec_bench.zig` (element-wise add,
/// dot product reduction, f32 map, byte map) plus a caller of a small helper.
const h07_kernels =
    \\hir 0.1
    \\module @h07
    \\func @vadd(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> void [cc(c), export] {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %pa = ptrindex.i32 %a, %i
    \\    %pb = ptrindex.i32 %b, %i
    \\    %pc = ptrindex.i32 %c, %i
    \\    %x = load.i32 %pa [align(4)]
    \\    %y = load.i32 %pb [align(4)]
    \\    %s = add %x, %y
    \\    store %pc, %s [align(4)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
    \\func @dot(%a: ptr<host>, %b: ptr<host>, %n: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(0, 0)
    \\lp(%i: isize, %acc: i32):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %pa = ptrindex.i32 %a, %i
    \\    %pb = ptrindex.i32 %b, %i
    \\    %x = load.i32 %pa [align(4)]
    \\    %y = load.i32 %pb [align(4)]
    \\    %m = mul %x, %y
    \\    %acc1 = add %acc, %m
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\func @fmap(%a: ptr<host>, %c: ptr<host>, %n: isize) -> void [cc(c), export] {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %pa = ptrindex.f32 %a, %i
    \\    %pc = ptrindex.f32 %c, %i
    \\    %x = load.f32 %pa [align(4)]
    \\    %y = fmul %x, 1.5
    \\    %z = fadd %y, 0.25
    \\    store %pc, %z [align(4)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
    \\func @bytes(%a: ptr<host>, %c: ptr<host>, %n: isize) -> void [cc(c), export] {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %pa = ptrindex.i8 %a, %i
    \\    %pc = ptrindex.i8 %c, %i
    \\    %x = load.i8 %pa [align(1)]
    \\    %y = xor %x, 90
    \\    %z = add %y, 7
    \\    store %pc, %z [align(1)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
    \\func @mix(%x: i64, %y: i64) -> i64 {
    \\entry:
    \\    %a = mul %x, 31
    \\    %b = xor %a, %y
    \\    %c = add %b, 17
    \\    %d = mul %c, %x
    \\    %e = sub %d, %y
    \\    ret %e
    \\}
    \\func @use_mix(%p: i64, %q: i64) -> i64 [cc(c), export] {
    \\entry:
    \\    %r = call @mix(%p, %q)
    \\    ret %r
    \\}
;

fn textBytes(alloc: std.mem.Allocator, t: target_mod.Target, src: []const u8, lvl: @import("../opt/pipeline.zig").OptLevel) !u64 {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const feats = features_mod.TargetFeatures.baselineFor(t);
    _ = try pipeline.runWithFeatures(alloc, &mod, t, feats, lvl, null);
    var img = try compileModuleToImageWithOptions(alloc, t, feats, &mod, .{ .opt_level = @backingInt(lvl) });
    defer img.deinit();
    var n: u64 = 0;
    for (img.sections.items) |*s| {
        if (s.kind == .text) n += s.logicalSize();
    }
    return n;
}

test "H07 Os/Oz size policy: code size never exceeds O1 on the benchmark kernels and the vectorizer fixture, all four P0 targets" {
    const vectorize = @import("../opt/vectorize.zig");
    const alloc = std.testing.allocator;
    const targets = [_]target_mod.Target{ target_mod.Target.aarch64_macos, target_mod.Target.aarch64_linux, target_mod.Target.x86_64_linux, target_mod.Target.x86_64_windows };
    for ([_][]const u8{ h07_kernels, vectorize.fixture_src }) |src| {
        for (targets) |t| {
            const o1 = try textBytes(alloc, t, src, .o1);
            const os = try textBytes(alloc, t, src, .os);
            const oz = try textBytes(alloc, t, src, .oz);
            if (os > o1 or oz > o1) std.debug.print("{s}-{s}: O1={d} Os={d} Oz={d}\n", .{ @tagName(t.arch), @tagName(t.os), o1, os, oz });
            try std.testing.expect(os <= o1);
            try std.testing.expect(oz <= o1);
        }
    }
}
