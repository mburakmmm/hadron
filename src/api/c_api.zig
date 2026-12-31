const std = @import("std");
const hadron = @import("hadron");

const version = hadron.version;
const ids = hadron.ids;
const limits_mod = hadron.limits;
const context_mod = hadron.context;
const pool_mod = hadron.pool;
const diag_mod = hadron.diag;
const types_mod = hadron.hir.types;
const opcodes_mod = hadron.hir.opcodes;
const module_mod = hadron.hir.module;
const parser_mod = hadron.hir.parser;
const printer_mod = hadron.hir.printer;
const verifier_mod = hadron.hir.verifier;
const target_mod = hadron.target.descriptor;
const features_mod = hadron.target.features;
const aot_mod = hadron.codegen.aot;
const opt_pipeline_mod = hadron.opt.pipeline;
const interp_mod = hadron.interp.engine;
const value_mod = hadron.interp.value;

const c_alloc: std.mem.Allocator = std.heap.smp_allocator;

const Status = version.Status;

fn statusCode(s: Status) i32 {
    return @backingInt(s);
}

const MAGIC_CONTEXT: u32 = 0x4843_4358; // HCCX
const MAGIC_TARGET: u32 = 0x4843_5447; // HCTG
const MAGIC_MODULE: u32 = 0x4843_4D44; // HCMD
const MAGIC_DIAGS: u32 = 0x4843_4447; // HCDG
const MAGIC_BUFFER: u32 = 0x4843_4246; // HCBF
const MAGIC_INTERP: u32 = 0x4843_4952; // HCIR
const MAGIC_DEAD: u32 = 0xDEAD_DEAD;

const HC_CONTEXT_OPTIONS_VERSION: u32 = 1;

const CContextOptions = extern struct {
    struct_size: u32,
    version: u32,
    max_input_bytes: u64,
    max_ir_values: u64,
    max_diagnostics: u32,
    reserved: u32,
    max_interp_steps: u64,
    // ABI 0.6; a caller built for an older version passes a smaller `struct_size`.
    max_nesting_depth: u32,
    max_types: u32,
    max_symbols: u32,
    max_functions: u32,
    max_blocks_per_func: u32,
    max_insts_per_func: u32,
    max_vector_lanes: u32,
    max_aggregate_fields: u32,

    const size_0_1 = @offsetOf(CContextOptions, "max_nesting_depth");
};

const CDiagnosticView = extern struct {
    struct_size: u32,
    severity: u32,
    code: [*]const u8,
    code_len: u64,
    message: [*]const u8,
    message_len: u64,
    has_span: u8,
    reserved: [3]u8,
    span_start: u32,
    span_end: u32,
    span_line: u32,
    span_col: u32,
};

const CValue = extern struct {
    kind: u32,
    reserved: u32,
    bits: u64,
};

const ContextHandle = struct {
    magic: u32 = MAGIC_CONTEXT,
    ctx: context_mod.Context,
};

const TargetHandle = struct {
    magic: u32 = MAGIC_TARGET,
    ctx_handle: *ContextHandle,
    target: target_mod.Target,
    /// Effective ISA features used by `hc_emit_object` (baseline until `hc_target_set_cpu`).
    features: features_mod.TargetFeatures,
    /// Canonical `+f1,+f2` spelling of `features`, owned by the handle.
    feature_buf: [256]u8 = undefined,
    feature_len: usize = 0,

    fn setFeatures(self: *TargetHandle, tf: features_mod.TargetFeatures) error{NoSpaceLeft}!void {
        var tmp: [256]u8 = undefined;
        const text = try features_mod.writeCanonical(tf, &tmp);
        self.features = tf;
        @memcpy(self.feature_buf[0..text.len], text);
        self.feature_len = text.len;
    }
};

const ModuleHandle = struct {
    magic: u32 = MAGIC_MODULE,
    ctx_handle: *ContextHandle,
    mod: module_mod.Module,
};

const DiagnosticsHandle = struct {
    magic: u32 = MAGIC_DIAGS,
    bag: diag_mod.DiagnosticBag,
};

const BufferHandle = struct {
    magic: u32 = MAGIC_BUFFER,
    bytes: []u8,
};

const InterpResultHandle = struct {
    magic: u32 = MAGIC_INTERP,
    outcome: interp_mod.ExecOutcome,
};

fn sliceFromC(ptr: ?[*]const u8, len: u64) ?[]const u8 {
    if (len == 0) return &.{};
    const p = ptr orelse return null;
    const len_usize = std.math.cast(usize, len) orelse return null;
    return p[0..len_usize];
}

fn cTypeToTypeId(code: u32) ?ids.TypeId {
    return switch (code) {
        0 => types_mod.TypePool.void_id,
        1 => types_mod.TypePool.bool_id,
        2 => types_mod.TypePool.i8_id,
        3 => types_mod.TypePool.i16_id,
        4 => types_mod.TypePool.i32_id,
        5 => types_mod.TypePool.i64_id,
        6 => types_mod.TypePool.isize_id,
        7 => types_mod.TypePool.f32_id,
        8 => types_mod.TypePool.f64_id,
        9 => types_mod.TypePool.ptr_host_id,
        else => null,
    };
}

fn cValToRuntime(v: CValue) ?value_mod.RuntimeValue {
    return switch (v.kind) {
        1 => if (v.bits <= 1) .{ .bool_val = v.bits != 0 } else null,
        2 => .{ .i8_val = @truncate(v.bits) },
        3 => .{ .i16_val = @truncate(v.bits) },
        4 => .{ .i32_val = @truncate(v.bits) },
        5 => .{ .i64_val = v.bits },
        6 => .{ .isize_val = v.bits },
        7 => .{ .f32_bits = @truncate(v.bits) },
        8 => .{ .f64_bits = v.bits },
        else => null,
    };
}

fn runtimeToCVal(rv: value_mod.RuntimeValue) ?CValue {
    return switch (rv) {
        .bool_val => |b| .{ .kind = 1, .reserved = 0, .bits = if (b) 1 else 0 },
        .i8_val => |v| .{ .kind = 2, .reserved = 0, .bits = v },
        .i16_val => |v| .{ .kind = 3, .reserved = 0, .bits = v },
        .i32_val => |v| .{ .kind = 4, .reserved = 0, .bits = v },
        .i64_val => |v| .{ .kind = 5, .reserved = 0, .bits = v },
        .isize_val => |v| .{ .kind = 6, .reserved = 0, .bits = v },
        .f32_bits => |v| .{ .kind = 7, .reserved = 0, .bits = v },
        .f64_bits => |v| .{ .kind = 8, .reserved = 0, .bits = v },
        .i128_val, .f16_bits, .bf16_bits, .ptr_val, .fnptr_val, .vec_val, .agg_val => null,
    };
}

fn mapParseError(err: anyerror) i32 {
    return statusCode(switch (err) {
        error.OutOfMemory => .out_of_memory,
        error.ResourceLimitExceeded, error.IdOverflow => .resource_limit,
        error.UnsupportedVersion, error.UnsupportedCapability => .unsupported,
        else => .invalid_input,
    });
}

fn mapModuleError(err: anyerror) i32 {
    return statusCode(switch (err) {
        error.OutOfMemory => .out_of_memory,
        error.ResourceLimitExceeded, error.IdOverflow => .resource_limit,
        else => .invalid_argument,
    });
}

fn publishDiagnostics(diag_out: ?*?*DiagnosticsHandle, bag: *diag_mod.DiagnosticBag) error{OutOfMemory}!void {
    if (diag_out) |out_slot| {
        if (bag.count() == 0) {
            out_slot.* = null;
            return;
        }
        const dh = try c_alloc.create(DiagnosticsHandle);
        dh.* = .{ .bag = bag.* };
        // Transfer ownership of bag to DiagnosticsHandle.
        bag.* = diag_mod.DiagnosticBag.init(c_alloc, 0);
        out_slot.* = dh;
    }
}

export fn hc_get_abi_version() callconv(.c) u32 {
    return version.packAbiVersion();
}

export fn hc_status_name(status: i32) callconv(.c) [*:0]const u8 {
    if (Status.fromInt(status)) |known| {
        return known.name().ptr;
    }
    return "unknown";
}

export fn hc_context_create(opts: ?*const CContextOptions, out: ?*?*ContextHandle) callconv(.c) i32 {
    const out_slot = out orelse return statusCode(.invalid_argument);
    out_slot.* = null;

    var limits: limits_mod.ResourceLimits = .{};
    if (opts) |given| {
        if (given.struct_size < CContextOptions.size_0_1) return statusCode(.invalid_argument);
        if (given.version != HC_CONTEXT_OPTIONS_VERSION) return statusCode(.unsupported);
        var o = std.mem.zeroes(CContextOptions);
        const n = @min(given.struct_size, @sizeOf(CContextOptions));
        @memcpy(std.mem.asBytes(&o)[0..n], @as([*]const u8, @ptrCast(given))[0..n]);
        inline for (comptime std.enums.values(limits_mod.Limit)) |l| {
            const value = @field(o, if (l == .max_values_per_func) "max_ir_values" else @tagName(l));
            if (value != 0 and !limits.set(l, value)) return statusCode(.invalid_argument);
        }
    }

    const handle = c_alloc.create(ContextHandle) catch return statusCode(.out_of_memory);
    handle.* = .{
        .ctx = context_mod.Context.init(c_alloc, limits),
    };
    out_slot.* = handle;
    return statusCode(.ok);
}

export fn hc_context_destroy(ctx: ?*ContextHandle) callconv(.c) i32 {
    const h = ctx orelse return statusCode(.invalid_argument);
    if (h.magic != MAGIC_CONTEXT) return statusCode(.stale_handle);
    h.ctx.deinit() catch return statusCode(.busy);
    h.magic = MAGIC_DEAD;
    c_alloc.destroy(h);
    return statusCode(.ok);
}

export fn hc_target_create(
    ctx: ?*ContextHandle,
    triple: ?[*]const u8,
    len: u64,
    out: ?*?*TargetHandle,
) callconv(.c) i32 {
    const out_slot = out orelse return statusCode(.invalid_argument);
    out_slot.* = null;
    const ch = ctx orelse return statusCode(.invalid_argument);
    if (ch.magic != MAGIC_CONTEXT) return statusCode(.stale_handle);
    const triple_slice = sliceFromC(triple, len) orelse return statusCode(.invalid_argument);

    const tgt = target_mod.Target.fromTriple(triple_slice) catch return statusCode(.unsupported);
    const th = c_alloc.create(TargetHandle) catch return statusCode(.out_of_memory);
    ch.ctx.acquireChild();
    th.* = .{
        .ctx_handle = ch,
        .target = tgt,
        .features = features_mod.TargetFeatures.baselineFor(tgt),
    };
    th.setFeatures(th.features) catch {
        ch.ctx.releaseChild();
        c_alloc.destroy(th);
        return statusCode(.internal_error);
    };
    out_slot.* = th;
    return statusCode(.ok);
}

export fn hc_target_canonical_triple(
    target: ?*const TargetHandle,
    out_ptr: ?*?[*]const u8,
    out_len: ?*u64,
) callconv(.c) i32 {
    const th = target orelse return statusCode(.invalid_argument);
    if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);
    const p_slot = out_ptr orelse return statusCode(.invalid_argument);
    const l_slot = out_len orelse return statusCode(.invalid_argument);
    p_slot.* = th.target.canonical_triple.ptr;
    l_slot.* = th.target.canonical_triple.len;
    return statusCode(.ok);
}

const HC_CAP_INTERPRETER: u32 = 1 << 0;
const HC_CAP_AOT_O0: u32 = 1 << 1;
const HC_CAP_PIC_BASELINE: u32 = 1 << 2;
// ABI 0.2 (append-only): per-level AOT pipelines and effective SIMD width.
const HC_CAP_AOT_O1: u32 = 1 << 6;
const HC_CAP_AOT_O2: u32 = 1 << 7;
const HC_CAP_AOT_O3: u32 = 1 << 8;
const HC_CAP_AOT_OS: u32 = 1 << 9;
const HC_CAP_AOT_OZ: u32 = 1 << 10;
const HC_CAP_SIMD128: u32 = 1 << 11;
const HC_CAP_SIMD256: u32 = 1 << 12;

export fn hc_target_pointer_bits(target: ?*const TargetHandle, out_bits: ?*u32) callconv(.c) i32 {
    const th = target orelse return statusCode(.invalid_argument);
    if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);
    const slot = out_bits orelse return statusCode(.invalid_argument);
    slot.* = th.target.pointer_bits;
    return statusCode(.ok);
}

export fn hc_target_get_capabilities(target: ?*const TargetHandle, out_flags: ?*u32) callconv(.c) i32 {
    const th = target orelse return statusCode(.invalid_argument);
    if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);
    const slot = out_flags orelse return statusCode(.invalid_argument);
    const has_aot_o0 = switch (th.target.arch) {
        .aarch64 => th.target.object_format == .macho or th.target.object_format == .elf,
        .x86_64 => (th.target.abi == .sysv and th.target.object_format == .elf) or (th.target.abi == .win64 and th.target.object_format == .coff),
    };
    var flags: u32 = HC_CAP_INTERPRETER;
    if (has_aot_o0) flags |= HC_CAP_AOT_O0 | HC_CAP_PIC_BASELINE |
        HC_CAP_AOT_O1 | HC_CAP_AOT_O2 | HC_CAP_AOT_O3 | HC_CAP_AOT_OS | HC_CAP_AOT_OZ;
    // SIMD bits describe the effective feature set (`hc_target_set_cpu`), not the host.
    switch (th.features) {
        .aarch64 => |f| if (f.neon) {
            flags |= HC_CAP_SIMD128;
        },
        .x86_64 => |f| {
            if (f.sse2) flags |= HC_CAP_SIMD128;
            // 256-bit integer and FP vectors are both native only with AVX2.
            if (f.avx2) flags |= HC_CAP_SIMD256;
        },
    }
    slot.* = flags;
    return statusCode(.ok);
}

/// Selects the target CPU profile and `+f,-f` feature list for later `hc_emit_object` calls.
/// Either may be NULL/zero length (keep baseline). Validated against the target without host
/// contamination; on error the previous selection is kept. Not safe to call concurrently with
/// other calls that use the same target handle.
export fn hc_target_set_cpu(
    target: ?*TargetHandle,
    cpu: ?[*]const u8,
    cpu_len: u64,
    feature_list: ?[*]const u8,
    feature_len: u64,
) callconv(.c) i32 {
    const th = target orelse return statusCode(.invalid_argument);
    if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);
    const cpu_s: ?[]const u8 = if (cpu_len == 0) null else (sliceFromC(cpu, cpu_len) orelse return statusCode(.invalid_argument));
    const feat_s: ?[]const u8 = if (feature_len == 0) null else (sliceFromC(feature_list, feature_len) orelse return statusCode(.invalid_argument));
    const tf = features_mod.parseCpuAndFeatures(th.target, cpu_s, feat_s) catch |err| return statusCode(switch (err) {
        error.InvalidCpu, error.InvalidFeature => .invalid_argument,
        error.UnsupportedFeature => .unsupported,
    });
    th.setFeatures(tf) catch return statusCode(.internal_error);
    return statusCode(.ok);
}

/// Returns the effective canonical feature list (`+f1,+f2`, not NUL-terminated). The bytes are
/// owned by the target and stay valid until `hc_target_set_cpu` or `hc_target_destroy`.
export fn hc_target_get_features(
    target: ?*const TargetHandle,
    out_ptr: ?*?[*]const u8,
    out_len: ?*u64,
) callconv(.c) i32 {
    const th = target orelse return statusCode(.invalid_argument);
    if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);
    const p_slot = out_ptr orelse return statusCode(.invalid_argument);
    const l_slot = out_len orelse return statusCode(.invalid_argument);
    p_slot.* = &th.feature_buf;
    l_slot.* = th.feature_len;
    return statusCode(.ok);
}

export fn hc_target_destroy(target: ?*TargetHandle) callconv(.c) void {
    const th = target orelse return;
    if (th.magic != MAGIC_TARGET) return;
    th.ctx_handle.ctx.releaseChild();
    th.magic = MAGIC_DEAD;
    c_alloc.destroy(th);
}

export fn hc_module_parse(
    ctx: ?*ContextHandle,
    bytes: ?[*]const u8,
    len: u64,
    out: ?*?*ModuleHandle,
    diag: ?*?*DiagnosticsHandle,
) callconv(.c) i32 {
    if (diag) |d| d.* = null;
    const out_slot = out orelse return statusCode(.invalid_argument);
    out_slot.* = null;
    const ch = ctx orelse return statusCode(.invalid_argument);
    if (ch.magic != MAGIC_CONTEXT) return statusCode(.stale_handle);
    const src = sliceFromC(bytes, len) orelse return statusCode(.invalid_argument);

    var bag = diag_mod.DiagnosticBag.init(c_alloc, ch.ctx.limits.max_diagnostics);
    defer bag.deinit();

    var mod = parser_mod.parse(&ch.ctx, src, &bag) catch |err| {
        publishDiagnostics(diag, &bag) catch {};
        return mapParseError(err);
    };
    errdefer mod.deinit();

    const mh = c_alloc.create(ModuleHandle) catch return statusCode(.out_of_memory);
    mh.* = .{
        .ctx_handle = ch,
        .mod = mod,
    };
    publishDiagnostics(diag, &bag) catch {
        mh.mod.deinit();
        c_alloc.destroy(mh);
        return statusCode(.out_of_memory);
    };
    out_slot.* = mh;
    return statusCode(.ok);
}

export fn hc_module_create(
    ctx: ?*ContextHandle,
    name: ?[*]const u8,
    name_len: u64,
    out: ?*?*ModuleHandle,
) callconv(.c) i32 {
    const out_slot = out orelse return statusCode(.invalid_argument);
    out_slot.* = null;
    const ch = ctx orelse return statusCode(.invalid_argument);
    if (ch.magic != MAGIC_CONTEXT) return statusCode(.stale_handle);
    const mod_name = sliceFromC(name, name_len) orelse return statusCode(.invalid_argument);
    if (mod_name.len == 0) return statusCode(.invalid_argument);

    var mod = module_mod.Module.init(&ch.ctx) catch |err| return mapModuleError(err);
    errdefer mod.deinit();
    mod.setHeader(0, 1, mod_name, null) catch |err| return mapModuleError(err);

    const mh = c_alloc.create(ModuleHandle) catch return statusCode(.out_of_memory);
    mh.* = .{
        .ctx_handle = ch,
        .mod = mod,
    };
    out_slot.* = mh;
    return statusCode(.ok);
}

export fn hc_module_add_func(
    mod: ?*ModuleHandle,
    name: ?[*]const u8,
    name_len: u64,
    param_types: ?[*]const u32,
    param_count: u64,
    result_types: ?[*]const u32,
    result_count: u64,
    out_func_id: ?*u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const out_fid = out_func_id orelse return statusCode(.invalid_argument);
    const fn_name = sliceFromC(name, name_len) orelse return statusCode(.invalid_argument);
    if (fn_name.len == 0) return statusCode(.invalid_argument);

    const p_cnt = std.math.cast(usize, param_count) orelse return statusCode(.resource_limit);
    const r_cnt = std.math.cast(usize, result_count) orelse return statusCode(.resource_limit);
    if (p_cnt > 0 and param_types == null) return statusCode(.invalid_argument);
    if (r_cnt > 0 and result_types == null) return statusCode(.invalid_argument);

    var p_tys: std.ArrayList(ids.TypeId) = .empty;
    defer p_tys.deinit(c_alloc);
    p_tys.ensureTotalCapacity(c_alloc, p_cnt) catch return statusCode(.out_of_memory);
    if (param_types) |pt| {
        for (pt[0..p_cnt]) |raw_t| {
            const tid = cTypeToTypeId(raw_t) orelse return statusCode(.invalid_argument);
            if (!mh.mod.types.isValueType(tid)) return statusCode(.invalid_argument);
            p_tys.appendAssumeCapacity(tid);
        }
    }

    var r_tys: std.ArrayList(ids.TypeId) = .empty;
    defer r_tys.deinit(c_alloc);
    r_tys.ensureTotalCapacity(c_alloc, r_cnt) catch return statusCode(.out_of_memory);
    if (result_types) |rt| {
        for (rt[0..r_cnt]) |raw_t| {
            const tid = cTypeToTypeId(raw_t) orelse return statusCode(.invalid_argument);
            if (!mh.mod.types.isValueType(tid)) return statusCode(.invalid_argument);
            r_tys.appendAssumeCapacity(tid);
        }
    }

    const fid = mh.mod.createFunction(fn_name, p_tys.items, r_tys.items, .internal, false) catch |err| {
        return mapModuleError(err);
    };
    out_fid.* = fid.raw();
    return statusCode(.ok);
}

fn cAbiExtToEnum(raw: u32) ?types_mod.AbiExt {
    return switch (raw) {
        0 => .none,
        1 => .signext,
        2 => .zeroext,
        else => null,
    };
}

export fn hc_func_set_param_ext(
    mod: ?*ModuleHandle,
    func_id: u32,
    param_index: u32,
    abi_ext: u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const ext = cAbiExtToEnum(abi_ext) orelse return statusCode(.invalid_argument);
    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    if (param_index >= func.params.items.len) return statusCode(.invalid_argument);
    func.setParamExt(param_index, ext);
    _ = mh.mod.bumpRevision();
    return statusCode(.ok);
}

export fn hc_func_set_result_ext(
    mod: ?*ModuleHandle,
    func_id: u32,
    result_index: u32,
    abi_ext: u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const ext = cAbiExtToEnum(abi_ext) orelse return statusCode(.invalid_argument);
    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    if (result_index >= func.result_types.items.len) return statusCode(.invalid_argument);
    func.setResultExt(result_index, ext);
    _ = mh.mod.bumpRevision();
    return statusCode(.ok);
}

export fn hc_func_add_block(
    mod: ?*ModuleHandle,
    func_id: u32,
    param_types: ?[*]const u32,
    param_count: u64,
    out_block_id: ?*u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const out_bid = out_block_id orelse return statusCode(.invalid_argument);

    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    const p_cnt = std.math.cast(usize, param_count) orelse return statusCode(.resource_limit);
    if (p_cnt > 0 and param_types == null) return statusCode(.invalid_argument);

    const bid = func.createBlock(mh.mod.ctx.allocator, mh.mod.ctx.limits) catch |err| return mapModuleError(err);
    if (param_types) |pt| {
        for (pt[0..p_cnt]) |raw_t| {
            const tid = cTypeToTypeId(raw_t) orelse return statusCode(.invalid_argument);
            _ = func.addBlockParam(mh.mod.ctx.allocator, bid, tid, &mh.mod.types, mh.mod.ctx.limits) catch |err| {
                return mapModuleError(err);
            };
        }
    }
    _ = mh.mod.bumpRevision();
    out_bid.* = bid.raw();
    return statusCode(.ok);
}

export fn hc_func_get_param(
    mod: ?*const ModuleHandle,
    func_id: u32,
    param_index: u32,
    out_value_id: ?*u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const out_vid = out_value_id orelse return statusCode(.invalid_argument);
    const func = mh.mod.getFunctionConst(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    if (param_index >= func.params.items.len) return statusCode(.invalid_argument);
    out_vid.* = func.params.items[param_index].raw();
    return statusCode(.ok);
}

export fn hc_func_get_block_param(
    mod: ?*const ModuleHandle,
    func_id: u32,
    block_id: u32,
    param_index: u32,
    out_value_id: ?*u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const out_vid = out_value_id orelse return statusCode(.invalid_argument);
    const func = mh.mod.getFunctionConst(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    if (block_id >= func.blocks.items.len) return statusCode(.invalid_argument);
    const blk = &func.blocks.items[block_id];
    if (param_index >= blk.params.items.len) return statusCode(.invalid_argument);
    out_vid.* = blk.params.items[param_index].raw();
    return statusCode(.ok);
}

/// Declares a source file for `hc_func_set_loc` and `hc_func_set_next_loc`. Numbers start at 1.
export fn hc_module_add_file(mod: ?*ModuleHandle, number: u32, name: ?[*]const u8, name_len: u64) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const text = sliceFromC(name, name_len) orelse return statusCode(.invalid_argument);
    if (number == 0 or mh.mod.hasFile(number) or !module_mod.Module.validFileName(text)) return statusCode(.invalid_argument);
    mh.mod.addFile(number, text) catch |err| return mapModuleError(err);
    return statusCode(.ok);
}

fn setLoc(mod: ?*ModuleHandle, func_id: u32, file: u32, line: u32, column: u32, next: bool) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    var id: u32 = 0;
    if (line != 0) {
        const Loc = module_mod.Loc;
        if (func.is_declaration or !mh.mod.hasFile(file) or line > Loc.max_line or column > Loc.max_col) return statusCode(.invalid_argument);
        id = mh.mod.internLoc(.{ .file = file, .line = line, .col = column }) catch |err| return mapModuleError(err);
    }
    if (next) func.next_loc = id else {
        func.loc = id;
        _ = mh.mod.bumpRevision();
    }
    return statusCode(.ok);
}

/// Where the function starts in the program text. Line 0: unknown.
export fn hc_func_set_loc(mod: ?*ModuleHandle, func_id: u32, file: u32, line: u32, column: u32) callconv(.c) i32 {
    return setLoc(mod, func_id, file, line, column, false);
}

/// The place of all instructions appended to the function from now on. Line 0: unknown.
export fn hc_func_set_next_loc(mod: ?*ModuleHandle, func_id: u32, file: u32, line: u32, column: u32) callconv(.c) i32 {
    return setLoc(mod, func_id, file, line, column, true);
}

export fn hc_func_append_const_i64(
    mod: ?*ModuleHandle,
    func_id: u32,
    block_id: u32,
    value: i64,
    out_value_id: ?*u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const out_vid = out_value_id orelse return statusCode(.invalid_argument);
    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);

    const inst_id = func.appendRichInst(
        mh.mod.ctx.allocator,
        @fromBackingInt(@intCast(block_id)),
        @backingInt(opcodes_mod.Opcode.const_op),
        types_mod.TypePool.i64_id,
        &.{.{ .literal = .{ .int = value } }},
        &.{types_mod.TypePool.i64_id},
        &.{},
        .none,
        .{ .loc = func.next_loc },
        false,
        &mh.mod.types,
        mh.mod.ctx.limits,
    ) catch |err| return mapModuleError(err);

    _ = mh.mod.bumpRevision();
    out_vid.* = func.instResults(inst_id).?[0].raw();
    return statusCode(.ok);
}

export fn hc_func_append_binop(
    mod: ?*ModuleHandle,
    func_id: u32,
    block_id: u32,
    mnemonic: ?[*]const u8,
    mnemonic_len: u64,
    lhs_val: u32,
    rhs_val: u32,
    out_value_id: ?*u32,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const out_vid = out_value_id orelse return statusCode(.invalid_argument);
    const mn = sliceFromC(mnemonic, mnemonic_len) orelse return statusCode(.invalid_argument);
    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);

    const op = opcodes_mod.lookup(mn) orelse return statusCode(.unsupported);
    const meta = opcodes_mod.info(op);
    if (meta.syntax != .binop or meta.result_count != .one) return statusCode(.invalid_argument);

    const placeholder_res_ty: ids.TypeId = if (meta.family == .int_cmp or meta.family == .fp_cmp)
        types_mod.TypePool.bool_id
    else
        types_mod.TypePool.i64_id;

    const inst_id = func.appendRichInst(
        mh.mod.ctx.allocator,
        @fromBackingInt(@intCast(block_id)),
        @backingInt(op),
        types_mod.TypePool.void_id,
        &.{ .{ .value = @fromBackingInt(@intCast(lhs_val)) }, .{ .value = @fromBackingInt(@intCast(rhs_val)) } },
        &.{placeholder_res_ty},
        &.{},
        .none,
        .{ .loc = func.next_loc },
        false,
        &mh.mod.types,
        mh.mod.ctx.limits,
    ) catch |err| return mapModuleError(err);

    _ = mh.mod.bumpRevision();
    out_vid.* = func.instResults(inst_id).?[0].raw();
    return statusCode(.ok);
}

export fn hc_func_append_ret(
    mod: ?*ModuleHandle,
    func_id: u32,
    block_id: u32,
    values: ?[*]const u32,
    value_count: u64,
) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const func = mh.mod.getFunction(@fromBackingInt(@intCast(func_id))) orelse return statusCode(.invalid_argument);
    const v_cnt = std.math.cast(usize, value_count) orelse return statusCode(.resource_limit);
    if (v_cnt > 0 and values == null) return statusCode(.invalid_argument);

    var ops: std.ArrayList(module_mod.Operand) = .empty;
    defer ops.deinit(c_alloc);
    ops.ensureTotalCapacity(c_alloc, v_cnt) catch return statusCode(.out_of_memory);
    if (values) |vs| {
        for (vs[0..v_cnt]) |vid| {
            ops.appendAssumeCapacity(.{ .value = @fromBackingInt(@intCast(vid)) });
        }
    }

    _ = func.appendRichInst(
        mh.mod.ctx.allocator,
        @fromBackingInt(@intCast(block_id)),
        @backingInt(opcodes_mod.Opcode.ret),
        types_mod.TypePool.void_id,
        ops.items,
        &.{},
        &.{},
        .none,
        .{ .loc = func.next_loc },
        false,
        &mh.mod.types,
        mh.mod.ctx.limits,
    ) catch |err| return mapModuleError(err);

    _ = mh.mod.bumpRevision();
    return statusCode(.ok);
}

export fn hc_module_verify(mod: ?*ModuleHandle, diag: ?*?*DiagnosticsHandle) callconv(.c) i32 {
    if (diag) |d| d.* = null;
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);

    var bag = diag_mod.DiagnosticBag.init(c_alloc, mh.mod.ctx.limits.max_diagnostics);
    defer bag.deinit();

    verifier_mod.verify(&mh.mod, &bag, .{}) catch |err| {
        publishDiagnostics(diag, &bag) catch {};
        return switch (err) {
            error.OutOfMemory => statusCode(.out_of_memory),
            error.VerificationFailed => statusCode(.verification_failed),
        };
    };
    publishDiagnostics(diag, &bag) catch return statusCode(.out_of_memory);
    return statusCode(.ok);
}

export fn hc_module_print(mod: ?*const ModuleHandle, out: ?*?*BufferHandle) callconv(.c) i32 {
    const out_slot = out orelse return statusCode(.invalid_argument);
    out_slot.* = null;
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);

    var aw: std.Io.Writer.Allocating = .init(c_alloc);
    errdefer aw.deinit();
    printer_mod.printModule(&mh.mod, &aw.writer) catch |err| {
        return switch (err) {
            error.WriteFailed => statusCode(.out_of_memory),
            else => statusCode(.internal_error),
        };
    };

    const owned = aw.toOwnedSlice() catch return statusCode(.out_of_memory);
    errdefer c_alloc.free(owned);

    const bh = c_alloc.create(BufferHandle) catch return statusCode(.out_of_memory);
    bh.* = .{ .bytes = owned };
    out_slot.* = bh;
    return statusCode(.ok);
}

export fn hc_module_destroy(mod: ?*ModuleHandle) callconv(.c) i32 {
    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    mh.mod.deinit();
    mh.magic = MAGIC_DEAD;
    c_alloc.destroy(mh);
    return statusCode(.ok);
}

export fn hc_buffer_view(buf: ?*const BufferHandle, data: ?*?[*]const u8, len: ?*u64) callconv(.c) i32 {
    const bh = buf orelse return statusCode(.invalid_argument);
    if (bh.magic != MAGIC_BUFFER) return statusCode(.stale_handle);
    const data_slot = data orelse return statusCode(.invalid_argument);
    const len_slot = len orelse return statusCode(.invalid_argument);
    data_slot.* = bh.bytes.ptr;
    len_slot.* = bh.bytes.len;
    return statusCode(.ok);
}

export fn hc_buffer_destroy(buf: ?*BufferHandle) callconv(.c) void {
    const bh = buf orelse return;
    if (bh.magic != MAGIC_BUFFER) return;
    c_alloc.free(bh.bytes);
    bh.magic = MAGIC_DEAD;
    c_alloc.destroy(bh);
}

export fn hc_diagnostics_count(diag: ?*const DiagnosticsHandle, out_count: ?*u64) callconv(.c) i32 {
    const dh = diag orelse return statusCode(.invalid_argument);
    if (dh.magic != MAGIC_DIAGS) return statusCode(.stale_handle);
    const slot = out_count orelse return statusCode(.invalid_argument);
    slot.* = dh.bag.count();
    return statusCode(.ok);
}

export fn hc_diagnostics_get(diag: ?*const DiagnosticsHandle, index: u64, out_view: ?*CDiagnosticView) callconv(.c) i32 {
    const dh = diag orelse return statusCode(.invalid_argument);
    if (dh.magic != MAGIC_DIAGS) return statusCode(.stale_handle);
    const view = out_view orelse return statusCode(.invalid_argument);
    if (index >= dh.bag.count()) return statusCode(.invalid_argument);

    const d = dh.bag.items.items[@intCast(index)];
    view.* = .{
        .struct_size = @sizeOf(CDiagnosticView),
        .severity = switch (d.severity) {
            .@"error" => 0,
            .warning => 1,
            .note => 2,
        },
        .code = d.code.ptr,
        .code_len = d.code.len,
        .message = d.message.ptr,
        .message_len = d.message.len,
        .has_span = if (d.span != null) 1 else 0,
        .reserved = .{ 0, 0, 0 },
        .span_start = if (d.span) |s| s.start else 0,
        .span_end = if (d.span) |s| s.end else 0,
        .span_line = if (d.span) |s| s.line else 0,
        .span_col = if (d.span) |s| s.col else 0,
    };
    return statusCode(.ok);
}

export fn hc_diagnostics_destroy(diag: ?*DiagnosticsHandle) callconv(.c) void {
    const dh = diag orelse return;
    if (dh.magic != MAGIC_DIAGS) return;
    dh.bag.deinit();
    dh.magic = MAGIC_DEAD;
    c_alloc.destroy(dh);
}

export fn hc_interp_run(
    mod: ?*const ModuleHandle,
    target: ?*const TargetHandle,
    func_name: ?[*]const u8,
    func_name_len: u64,
    args: ?[*]const CValue,
    arg_count: u64,
    out_result: ?*?*InterpResultHandle,
) callconv(.c) i32 {
    const out_slot = out_result orelse return statusCode(.invalid_argument);
    out_slot.* = null;

    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const fn_name = sliceFromC(func_name, func_name_len) orelse return statusCode(.invalid_argument);
    if (fn_name.len == 0) return statusCode(.invalid_argument);

    var resolved_target: ?target_mod.Target = null;
    if (target) |th| {
        if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);
        resolved_target = th.target;
    }

    const a_cnt = std.math.cast(usize, arg_count) orelse return statusCode(.resource_limit);
    if (a_cnt > 0 and args == null) return statusCode(.invalid_argument);

    var rt_args: std.ArrayList(value_mod.RuntimeValue) = .empty;
    defer rt_args.deinit(c_alloc);
    rt_args.ensureTotalCapacity(c_alloc, a_cnt) catch return statusCode(.out_of_memory);
    if (args) |c_args| {
        for (c_args[0..a_cnt]) |ca| {
            const rv = cValToRuntime(ca) orelse return statusCode(.invalid_argument);
            rt_args.appendAssumeCapacity(rv);
        }
    }

    var outcome = interp_mod.runFunction(c_alloc, &mh.mod, fn_name, rt_args.items, .{
        .target = resolved_target,
    }) catch |err| {
        return statusCode(switch (err) {
            error.ModuleNotVerified => .verification_failed,
            error.UnsupportedTarget => .unsupported,
            error.FunctionNotFound, error.FunctionIsDeclaration, error.ArgumentCountMismatch, error.ArgumentTypeMismatch => .invalid_argument,
            error.OutOfMemory => .out_of_memory,
        });
    };
    errdefer outcome.deinit();

    const rh = c_alloc.create(InterpResultHandle) catch return statusCode(.out_of_memory);
    rh.* = .{ .outcome = outcome };
    out_slot.* = rh;
    return statusCode(.ok);
}

export fn hc_interp_result_kind(res: ?*const InterpResultHandle, out_kind: ?*u32) callconv(.c) i32 {
    const rh = res orelse return statusCode(.invalid_argument);
    if (rh.magic != MAGIC_INTERP) return statusCode(.stale_handle);
    const slot = out_kind orelse return statusCode(.invalid_argument);
    slot.* = switch (rh.outcome.status) {
        .returned => 0,
        .trapped => 1,
        .memory_violation => 2,
        .resource_limit => 3,
        .unsupported => 4,
    };
    return statusCode(.ok);
}

export fn hc_interp_result_steps(res: ?*const InterpResultHandle, out_steps: ?*u64) callconv(.c) i32 {
    const rh = res orelse return statusCode(.invalid_argument);
    if (rh.magic != MAGIC_INTERP) return statusCode(.stale_handle);
    const slot = out_steps orelse return statusCode(.invalid_argument);
    slot.* = rh.outcome.steps_executed;
    return statusCode(.ok);
}

export fn hc_interp_result_value_count(res: ?*const InterpResultHandle, out_count: ?*u64) callconv(.c) i32 {
    const rh = res orelse return statusCode(.invalid_argument);
    if (rh.magic != MAGIC_INTERP) return statusCode(.stale_handle);
    const slot = out_count orelse return statusCode(.invalid_argument);
    slot.* = switch (rh.outcome.status) {
        .returned => |vals| vals.len,
        else => 0,
    };
    return statusCode(.ok);
}

export fn hc_interp_result_value_get(res: ?*const InterpResultHandle, index: u64, out_val: ?*CValue) callconv(.c) i32 {
    const rh = res orelse return statusCode(.invalid_argument);
    if (rh.magic != MAGIC_INTERP) return statusCode(.stale_handle);
    const slot = out_val orelse return statusCode(.invalid_argument);
    switch (rh.outcome.status) {
        .returned => |vals| {
            if (index >= vals.len) return statusCode(.invalid_argument);
            slot.* = runtimeToCVal(vals[@intCast(index)]) orelse return statusCode(.unsupported);
            return statusCode(.ok);
        },
        else => return statusCode(.invalid_argument),
    }
}

export fn hc_interp_result_message(
    res: ?*const InterpResultHandle,
    out_ptr: ?*?[*]const u8,
    out_len: ?*u64,
) callconv(.c) i32 {
    const rh = res orelse return statusCode(.invalid_argument);
    if (rh.magic != MAGIC_INTERP) return statusCode(.stale_handle);
    const p_slot = out_ptr orelse return statusCode(.invalid_argument);
    const l_slot = out_len orelse return statusCode(.invalid_argument);
    const msg: []const u8 = switch (rh.outcome.status) {
        .returned => "",
        .trapped => |m| m,
        .memory_violation => |mv| @tagName(mv),
        .resource_limit => |rl| @tagName(rl),
        .unsupported => |m| m,
    };
    p_slot.* = msg.ptr;
    l_slot.* = msg.len;
    return statusCode(.ok);
}

export fn hc_interp_result_destroy(res: ?*InterpResultHandle) callconv(.c) void {
    const rh = res orelse return;
    if (rh.magic != MAGIC_INTERP) return;
    rh.outcome.deinit();
    rh.magic = MAGIC_DEAD;
    c_alloc.destroy(rh);
}

fn emitSingleDiag(diag_out: ?*?*DiagnosticsHandle, max_diags: u32, code: []const u8, msg: []const u8) void {
    const slot = diag_out orelse return;
    var bag = diag_mod.DiagnosticBag.init(c_alloc, max_diags);
    defer bag.deinit();
    bag.add(code, .@"error", null, null, null, "{s}", .{msg}) catch {
        slot.* = null;
        return;
    };
    publishDiagnostics(slot, &bag) catch {
        slot.* = null;
    };
}

const HC_EMIT_OPTIONS_VERSION: u32 = 1;
const HC_EMIT_PIC: u32 = 1 << 0;
const HC_EMIT_NO_UNWIND_TABLES: u32 = 1 << 1;
const HC_EMIT_NO_LINE_TABLES: u32 = 1 << 2;

const CEmitOptions = extern struct {
    struct_size: u32,
    version: u32,
    opt_level: u32,
    flags: u32,
};

export fn hc_emit_object(
    mod: ?*const ModuleHandle,
    target: ?*const TargetHandle,
    opt_level: u32,
    out: ?*?*BufferHandle,
    diag_out: ?*?*DiagnosticsHandle,
) callconv(.c) i32 {
    return emitObject(mod, target, opt_level, 0, out, diag_out);
}

export fn hc_emit_object_with_options(
    mod: ?*const ModuleHandle,
    target: ?*const TargetHandle,
    opts: ?*const CEmitOptions,
    out: ?*?*BufferHandle,
    diag_out: ?*?*DiagnosticsHandle,
) callconv(.c) i32 {
    if (diag_out) |d| d.* = null;
    if (out) |o| o.* = null;
    const o = opts orelse return statusCode(.invalid_argument);
    if (o.struct_size < @sizeOf(CEmitOptions)) return statusCode(.invalid_argument);
    if (o.version != HC_EMIT_OPTIONS_VERSION or o.flags & ~(HC_EMIT_PIC | HC_EMIT_NO_UNWIND_TABLES | HC_EMIT_NO_LINE_TABLES) != 0) return statusCode(.unsupported);
    return emitObject(mod, target, o.opt_level, o.flags, out, diag_out);
}

fn emitObject(
    mod: ?*const ModuleHandle,
    target: ?*const TargetHandle,
    opt_level: u32,
    flags: u32,
    out: ?*?*BufferHandle,
    diag_out: ?*?*DiagnosticsHandle,
) i32 {
    if (diag_out) |d| d.* = null;
    const out_slot = out orelse return statusCode(.invalid_argument);
    out_slot.* = null;

    const mh = mod orelse return statusCode(.invalid_argument);
    if (mh.magic != MAGIC_MODULE) return statusCode(.stale_handle);
    const th = target orelse return statusCode(.invalid_argument);
    if (th.magic != MAGIC_TARGET) return statusCode(.stale_handle);

    const max_diags = mh.ctx_handle.ctx.limits.max_diagnostics;
    if (!mh.mod.isVerified()) {
        emitSingleDiag(diag_out, max_diags, "AOT-E001", "module must be verified before emitting object code");
        return statusCode(.verification_failed);
    }
    const level = opt_pipeline_mod.OptLevel.fromU32(opt_level) orelse {
        emitSingleDiag(diag_out, max_diags, "AOT-E002", "unknown optimization level (supported: HC_OPT_O0..HC_OPT_OZ)");
        return statusCode(.unsupported);
    };

    // Honor the CPU/feature selection made with `hc_target_set_cpu` (baseline by default).
    const tf = th.features;

    var pool = pool_mod.Pool.init(c_alloc);
    defer pool.deinit();
    const scratch = pool.allocator();

    const pool_bytes: []u8 = blk_emit: {
        if (level != .o0 or hadron.opt.expand.isNeeded(&mh.mod, th.target, tf)) {
            // Optimize on a private module copy so caller's `const hc_module_t *` remains immutable.
            var printed: std.Io.Writer.Allocating = .init(scratch);
            defer printed.deinit();
            printer_mod.printModule(&mh.mod, &printed.writer) catch return statusCode(.out_of_memory);

            // The text is the compiler's own, and its size no business of the caller.
            var tmp_limits = mh.ctx_handle.ctx.limits;
            tmp_limits.max_input_bytes = std.math.maxInt(u64);
            var tmp_ctx = context_mod.Context.init(scratch, tmp_limits);
            defer tmp_ctx.deinit() catch {};
            var tmp_diags = diag_mod.DiagnosticBag.init(scratch, max_diags);
            defer tmp_diags.deinit();

            var opt_mod = parser_mod.parse(&tmp_ctx, printed.written(), &tmp_diags) catch |err| {
                emitSingleDiag(diag_out, max_diags, "OPT-E001", if (tmp_diags.count() > 0) tmp_diags.items.items[0].message else @errorName(err));
                return switch (err) {
                    error.OutOfMemory, error.ResourceLimitExceeded, error.IdOverflow => mapParseError(err),
                    else => statusCode(.internal_error),
                };
            };
            defer opt_mod.deinit();
            verifier_mod.verify(&opt_mod, &tmp_diags, .{}) catch return statusCode(.verification_failed);

            _ = opt_pipeline_mod.runWithFeatures(scratch, &opt_mod, th.target, tf, level, null) catch |err| {
                const st: Status = switch (err) {
                    error.OutOfMemory => .out_of_memory,
                    error.ResourceLimitExceeded, error.IdOverflow => .resource_limit,
                    error.UnsupportedAbiSignature, error.UnsupportedTailCall => .unsupported,
                    else => .internal_error,
                };
                var text: [96]u8 = undefined;
                const limit = if (err == error.ResourceLimitExceeded) opt_mod.limitHit() else null;
                emitSingleDiag(diag_out, max_diags, "OPT-E001", if (limit) |l|
                    std.fmt.bufPrint(&text, "resource limit {s} ({d}) exceeded", .{ @tagName(l), tmp_limits.get(l) }) catch unreachable
                else
                    @errorName(err));
                return statusCode(st);
            };
            break :blk_emit aot_mod.compileModuleToObjectWithOptions(scratch, th.target, tf, &opt_mod, .{ .opt_level = @backingInt(level), .pic = flags & HC_EMIT_PIC != 0, .unwind_tables = flags & HC_EMIT_NO_UNWIND_TABLES == 0, .line_tables = flags & HC_EMIT_NO_LINE_TABLES == 0 });
        } else {
            break :blk_emit aot_mod.compileModuleToObjectWithOptions(scratch, th.target, tf, &mh.mod, .{ .opt_level = 0, .pic = flags & HC_EMIT_PIC != 0, .unwind_tables = flags & HC_EMIT_NO_UNWIND_TABLES == 0, .line_tables = flags & HC_EMIT_NO_LINE_TABLES == 0 });
        }
    } catch |err| {
        const st: Status = switch (err) {
            error.ModuleNotVerified => .verification_failed,
            error.UnsupportedTarget, error.UnsupportedInstruction, error.UnsupportedAbiSignature, error.UnsupportedTailCall, error.UnsupportedTlsAlignment => .unsupported,
            error.OutOfMemory => .out_of_memory,
            error.LayoutOverflow, error.FrameOverflow, error.AddendOutOfRange, error.RelocationOverflow, error.OffsetOverflow, error.IdOverflow => .resource_limit,
            else => .internal_error,
        };
        emitSingleDiag(diag_out, max_diags, "AOT-E003", @errorName(err));
        return statusCode(st);
    };
    defer scratch.free(pool_bytes);
    const obj_bytes = c_alloc.dupe(u8, pool_bytes) catch return statusCode(.out_of_memory);
    errdefer c_alloc.free(obj_bytes);

    const bh = c_alloc.create(BufferHandle) catch return statusCode(.out_of_memory);
    bh.* = .{ .bytes = obj_bytes };
    out_slot.* = bh;
    return statusCode(.ok);
}

test "c api lifecycle, builder, parse, verify, and interp" {
    try std.testing.expectEqual(version.packAbiVersion(), hc_get_abi_version());
    try std.testing.expectEqualStrings("ok", std.mem.span(hc_status_name(0)));
    try std.testing.expectEqualStrings("unknown", std.mem.span(hc_status_name(1234)));

    var ctx: ?*ContextHandle = null;
    try std.testing.expectEqual(@as(i32, 0), hc_context_create(null, &ctx));

    var mod: ?*ModuleHandle = null;
    try std.testing.expectEqual(@as(i32, 0), hc_module_create(ctx, "c_builder", 9, &mod));

    // Context cannot be destroyed while module is live.
    try std.testing.expectEqual(statusCode(.busy), hc_context_destroy(ctx));

    var fid: u32 = 0;
    const p_types = [_]u32{5}; // HC_TYPE_I64
    const r_types = [_]u32{5};
    try std.testing.expectEqual(@as(i32, 0), hc_module_add_func(mod, "add10", 5, &p_types, 1, &r_types, 1, &fid));

    var bid: u32 = 0;
    try std.testing.expectEqual(@as(i32, 0), hc_func_add_block(mod, fid, null, 0, &bid));

    var p0: u32 = 0;
    try std.testing.expectEqual(@as(i32, 0), hc_func_get_param(mod, fid, 0, &p0));

    var c10: u32 = 0;
    try std.testing.expectEqual(@as(i32, 0), hc_func_append_const_i64(mod, fid, bid, 10, &c10));

    var sum_v: u32 = 0;
    try std.testing.expectEqual(@as(i32, 0), hc_func_append_binop(mod, fid, bid, "add", 3, p0, c10, &sum_v));
    try std.testing.expectEqual(@as(i32, 0), hc_func_append_ret(mod, fid, bid, &.{sum_v}, 1));

    var diag_h: ?*DiagnosticsHandle = null;
    try std.testing.expectEqual(@as(i32, 0), hc_module_verify(mod, &diag_h));
    try std.testing.expect(diag_h == null);

    var res_h: ?*InterpResultHandle = null;
    const arg = [_]CValue{.{ .kind = 5, .reserved = 0, .bits = 32 }};
    try std.testing.expectEqual(@as(i32, 0), hc_interp_run(mod, null, "add10", 5, &arg, 1, &res_h));
    defer hc_interp_result_destroy(res_h);

    var kind: u32 = 99;
    try std.testing.expectEqual(@as(i32, 0), hc_interp_result_kind(res_h, &kind));
    try std.testing.expectEqual(@as(u32, 0), kind);

    var out_val: CValue = undefined;
    try std.testing.expectEqual(@as(i32, 0), hc_interp_result_value_get(res_h, 0, &out_val));
    try std.testing.expectEqual(@as(u64, 42), out_val.bits);

    // Test hc_emit_object: negative unknown-level rejection + positive O2/O0 Mach-O emission.
    var tgt_h: ?*TargetHandle = null;
    try std.testing.expectEqual(@as(i32, 0), hc_target_create(ctx, "aarch64-apple-darwin", 20, &tgt_h));

    var obj_buf: ?*BufferHandle = null;
    try std.testing.expectEqual(statusCode(.unsupported), hc_emit_object(mod, tgt_h, 6, &obj_buf, &diag_h));
    try std.testing.expect(obj_buf == null);
    try std.testing.expect(diag_h != null);
    hc_diagnostics_destroy(diag_h);
    diag_h = null;

    try std.testing.expectEqual(@as(i32, 0), hc_emit_object(mod, tgt_h, 2, &obj_buf, &diag_h));
    try std.testing.expect(diag_h == null);
    try std.testing.expect(obj_buf != null);
    try std.testing.expectEqual(@as(u32, 0xfeedfacf), std.mem.readInt(u32, obj_buf.?.bytes[0..4], .little));
    hc_buffer_destroy(obj_buf);
    obj_buf = null;

    try std.testing.expectEqual(@as(i32, 0), hc_emit_object(mod, tgt_h, 0, &obj_buf, &diag_h));
    try std.testing.expect(diag_h == null);
    try std.testing.expect(obj_buf != null);
    try std.testing.expectEqual(@as(u32, 0xfeedfacf), std.mem.readInt(u32, obj_buf.?.bytes[0..4], .little));
    hc_buffer_destroy(obj_buf);

    try std.testing.expectEqual(@as(i32, 0), hc_module_destroy(mod));
    hc_target_destroy(tgt_h);
    try std.testing.expectEqual(@as(i32, 0), hc_context_destroy(ctx));
}

test "C ABI narrow-integer param/result ext setters validate bounds and enum values" {
    var ctx: ?*ContextHandle = null;
    try std.testing.expectEqual(@as(i32, 0), hc_context_create(null, &ctx));
    defer _ = hc_context_destroy(ctx);

    var mod: ?*ModuleHandle = null;
    try std.testing.expectEqual(@as(i32, 0), hc_module_create(ctx, "abi_ext_c", 9, &mod));
    defer _ = hc_module_destroy(mod);

    const i8_t: u32 = 2; // TypePool.i8_id
    var fid: u32 = 0;
    try std.testing.expectEqual(@as(i32, 0), hc_module_add_func(mod, "f", 1, &.{i8_t}, 1, &.{i8_t}, 1, &fid));

    try std.testing.expectEqual(@as(i32, 0), hc_func_set_param_ext(mod, fid, 0, 1));
    try std.testing.expectEqual(@as(i32, 0), hc_func_set_result_ext(mod, fid, 0, 2));
    try std.testing.expectEqual(statusCode(.invalid_argument), hc_func_set_param_ext(mod, fid, 1, 1));
    try std.testing.expectEqual(statusCode(.invalid_argument), hc_func_set_result_ext(mod, fid, 0, 99));

    const f = mod.?.mod.getFunction(@fromBackingInt(@intCast(fid))).?;
    try std.testing.expectEqual(types_mod.AbiExt.signext, f.paramExt(0));
    try std.testing.expectEqual(types_mod.AbiExt.zeroext, f.resultExt(0));
}
