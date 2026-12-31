const std = @import("std");
const unwind = @import("unwind.zig");
const stack_map = @import("stack_map.zig");
const line_tables = @import("lines.zig");
const builtin = @import("builtin");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const features_mod = @import("../target/features.zig");
const mir = @import("../mir/mir.zig");
const expand = @import("../opt/expand.zig");
const regalloc = @import("../mir/regalloc.zig");
const selector = @import("../targets/aarch64/selector.zig");
const switch_lower = @import("../mir/switch_lower.zig");
const aarch64_combines = @import("../targets/aarch64/combines.zig");
const mir_dce = @import("../mir/dce.zig");
const copy_prop = @import("../mir/copy_prop.zig");
const branch_fuse = @import("../mir/branch_fuse.zig");
const mir_peephole = @import("../mir/peephole.zig");
const jump_thread = @import("../mir/jump_thread.zig");
const tail_merge = @import("../mir/tail_merge.zig");
const a64_abi = @import("../targets/aarch64/abi.zig");
const tail_call = @import("../mir/tail_call.zig");
const carry_link = @import("../mir/carry_link.zig");
const shrink_wrap = @import("../mir/shrink_wrap.zig");
const const_hoist = @import("../mir/const_hoist.zig");
const mir_sched = @import("../mir/sched.zig");
const cost_mod = @import("../target/cost.zig");
const RegInfo = @import("../mir/reginfo.zig").RegInfo;

/// M05P/P3.1: compare-and-set ops whose result may be folded into the branch that tests it.
/// Selects of FP values take their compare only while the function has not run out of spill scratches: the
/// fused form may read four FP registers, and three are reserved.
const A64FusePolicy = struct {
    pub const max_select_users = 6;
    fp_selects: bool,

    pub fn fusable(_: A64FusePolicy, op: u16) bool {
        const a: selector.AArch64Op = @fromBackingInt(@intCast(op));
        return switch (a) {
            .cmp_set32, .cmp_set64, .cmp_set_imm32, .cmp_set_imm64, .fcmp_set32, .fcmp_set64, .cmp_chain => true,
            else => false,
        };
    }
    pub fn selectFused(self: A64FusePolicy, op: u16) ?u16 {
        const a: selector.AArch64Op = @fromBackingInt(@intCast(op));
        return switch (a) {
            .csel32 => @backingInt(selector.AArch64Op.csel_cmp32),
            .csel64 => @backingInt(selector.AArch64Op.csel_cmp64),
            .fcsel32 => if (self.fp_selects) @backingInt(selector.AArch64Op.fcsel_cmp32) else null,
            .fcsel64 => if (self.fp_selects) @backingInt(selector.AArch64Op.fcsel_cmp64) else null,
            else => null,
        };
    }
};
const X64FusePolicy = struct {
    /// Neighbours with the same question share one compare (`EmitCtx.asksAgain`).
    pub const max_select_users = 6;
    fp_selects: bool,

    pub fn fusable(_: X64FusePolicy, op: u16) bool {
        const x: x64_isel.X86Op = @fromBackingInt(@intCast(op));
        return x == .cmp_set or x == .cmp_set_imm or x == .fcmp_set or x == .fcmp_eq;
    }
    /// `fcmp_eq` needs two flags; only a branch tests both.
    pub fn selectTakes(_: X64FusePolicy, op: u16) bool {
        return op != @backingInt(x64_isel.X86Op.fcmp_eq);
    }
    pub fn selectFused(self: X64FusePolicy, op: u16) ?u16 {
        const x: x64_isel.X86Op = @fromBackingInt(@intCast(op));
        return switch (x) {
            .select => @backingInt(x64_isel.X86Op.select_cmp),
            .fselect => if (self.fp_selects) @backingInt(x64_isel.X86Op.fselect_cmp) else null,
            else => null,
        };
    }
};

/// P6.R14: the instructions whose code leaves the flags alone, and only those; what is missing here only costs
/// a carry a trip through a register.
const A64LinkPolicy = struct {
    pub fn isLink(_: A64LinkPolicy, i: @import("../mir/mir.zig").MInst) bool {
        return i.op == .target_op and i.target_opcode == @backingInt(selector.AArch64Op.add_carry);
    }
    pub fn keepsFlags(_: A64LinkPolicy, i: @import("../mir/mir.zig").MInst, _: []const @import("../mir/mir.zig").MOperand) bool {
        return switch (i.op) {
            .copy, .const_int, .spill_reload, .spill_store => true,
            .target_op => switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(i.target_opcode)))) {
                .ldr8, .ldr16, .ldr32, .ldr64, .str8, .str16, .str32, .str64, .add_imm32, .add_imm64, .sub_imm32, .sub_imm64, .add32, .add64, .sub32, .sub64, .and32, .and64, .orr32, .orr64, .eor32, .eor64, .mul32, .mul64, .madd32, .madd64, .umulh64, .smulh64, .shift_imm => true,
                else => false,
            },
            else => false,
        };
    }
};
const X64LinkPolicy = struct {
    /// Oz builds large constants with a shift (`movImm64Flags`).
    min_size: bool = false,

    pub fn isLink(_: X64LinkPolicy, i: @import("../mir/mir.zig").MInst) bool {
        return i.op == .target_op and i.target_opcode == @backingInt(x64_isel.X86Op.add_carry);
    }
    pub fn keepsFlags(p: X64LinkPolicy, i: @import("../mir/mir.zig").MInst, ops: []const @import("../mir/mir.zig").MOperand) bool {
        return switch (i.op) {
            .copy, .spill_reload, .spill_store => true,
            .const_int => ops[1].kind == .imm_i64 and ops[1].kind.imm_i64 != 0 and // zero is an `xor`
                (!p.min_size or @abs(ops[1].kind.imm_i64) <= std.math.maxInt(i32)),
            .target_op => switch (@as(x64_isel.X86Op, @fromBackingInt(@intCast(i.target_opcode)))) {
                .load, .store, .store_imm => true,
                else => false,
            },
            else => false,
        };
    }
};

const A64SchedPolicy = struct {
    pub fn classifyTargetOp(_: A64SchedPolicy, inst: @import("../mir/mir.zig").MInst, _: []const @import("../mir/mir.zig").MOperand, cpu: cost_mod.CpuModel) mir_sched.InstInfo {
        const a: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
        return switch (a) {
            .ldr8, .ldr16, .ldr32, .ldr64, .ldrf32, .ldrf64, .ldr128 => .{ .latency = cpu.load_lat, .mem = .load },
            .str8, .str16, .str32, .str64, .strf32, .strf64, .str128 => .{ .latency = cpu.store_lat, .mem = .store },
            .mul32, .mul64, .msub32, .msub64, .madd32, .madd64, .umulh64, .smulh64 => .{ .latency = cpu.int_mul_lat },
            .sdiv32, .sdiv64, .udiv32, .udiv64 => .{ .latency = cpu.int_div_lat },
            .fadd32, .fadd64, .fsub32, .fsub64, .fmin32, .fmin64, .fmax32, .fmax64, .fminnm32, .fminnm64, .fmaxnm32, .fmaxnm64, .frintm32, .frintm64, .frintp32, .frintp64, .frintz32, .frintz64, .frintn32, .frintn64, .fcvt_s2d, .fcvt_d2s, .scvtf32, .scvtf64, .ucvtf32, .ucvtf64, .scvtf32_x, .ucvtf32_x, .scvtf64_w, .ucvtf64_w, .fcvtzs32, .fcvtzs64, .fcvtzu32, .fcvtzu64, .fcvtzs_sat32, .fcvtzs_sat64, .fcvtzu_sat32, .fcvtzu_sat64 => .{ .latency = cpu.fp_alu_lat },
            .fmul32, .fmul64 => .{ .latency = cpu.fp_mul_lat },
            .fmadd32, .fmadd64 => .{ .latency = cpu.fp_fma_lat },
            .fdiv32, .fdiv64, .fsqrt32, .fsqrt64 => .{ .latency = cpu.fp_div_lat },
            .vadd, .vsub, .vqaddsub, .vaddlp, .vwiden, .vnarrow, .vabd, .vabs, .vneg, .vand, .vorr, .veor, .vnot, .vdup_gpr, .vdup_fp, .vec_imm, .vins_gpr, .vins_fp, .vins_dyn_gpr, .vins_dyn_fp, .vextract_gpr, .vextract_fp, .vextract_dyn_gpr, .vextract_dyn_fp, .vshuffle128, .vcmp, .vminmax, .vbsl, .vshift_imm, .vshift_reg, .vfcopysign32, .vfcopysign64 => .{ .latency = cpu.vec_alu_lat },
            .vmul, .vmulpair, .vdot, .vmull, .vmla => .{ .latency = cpu.vec_mul_lat },
            .vfadd32, .vfadd64, .vfsub32, .vfsub64, .vfmul32, .vfmul64, .vfmin32, .vfmin64, .vfmax32, .vfmax64, .vscvtf32, .vucvtf32, .vscvtf64, .vucvtf64, .vfcvtzs32, .vfcvtzs64, .vfcvtzu32, .vfcvtzu64, .vfcvtl, .vfcvtn => .{ .latency = cpu.vec_fp_lat },
            .vfmla32, .vfmla64 => .{ .latency = cpu.fp_fma_lat },
            .vfdiv32, .vfdiv64, .vfsqrt32, .vfsqrt64 => .{ .latency = cpu.fp_div_lat },
            .load_in_stack, .store_out_stack, .store_in_stack, .guard_trap, .add_trap_s32, .add_trap_s64, .add_trap_u32, .add_trap_u64, .sub_trap_s32, .sub_trap_s64, .sub_trap_u32, .sub_trap_u64, .mul_trap_s32, .mul_trap_s64, .mul_trap_u32, .mul_trap_u64, .memcpy_call, .memmove_call, .memset_call, .fence, .atomic_load, .atomic_store, .atomic_rmw, .atomic_cmpxchg => .{ .barrier = true },
            .add_carry => .{ .latency = cpu.int_alu_lat, .reads_flags = true },
            else => .{ .latency = cpu.int_alu_lat },
        };
    }
};

const X64SchedPolicy = struct {
    pub fn classifyTargetOp(_: X64SchedPolicy, inst: @import("../mir/mir.zig").MInst, ops: []const @import("../mir/mir.zig").MOperand, cpu: cost_mod.CpuModel) mir_sched.InstInfo {
        const x: x64_isel.X86Op = @fromBackingInt(@intCast(inst.target_opcode));
        return switch (x) {
            .load => .{ .latency = cpu.load_lat, .mem = .load },
            .store, .store_imm, .ymaskmov => .{ .latency = cpu.store_lat, .mem = .store },
            .mul_imm => .{ .latency = cpu.int_mul_lat },
            .alu => if (ops.len > 3 and ops[3].kind == .imm_u64 and ops[3].kind.imm_u64 == @backingInt(x64_isel.AluKind.mul))
                .{ .latency = cpu.int_mul_lat }
            else
                .{ .latency = cpu.int_alu_lat },
            .fbin => if (ops.len > 3 and ops[3].kind == .imm_u64) switch (@as(x64_isel.FBinKind, @fromBackingInt(@intCast(ops[3].kind.imm_u64)))) {
                .mul => .{ .latency = cpu.fp_mul_lat },
                .div => .{ .latency = cpu.fp_div_lat },
                .add, .sub => .{ .latency = cpu.fp_alu_lat },
            } else .{ .latency = cpu.fp_alu_lat },
            .funary => if (ops.len > 4 and ops[4].kind == .imm_u64 and ops[4].kind.imm_u64 == @backingInt(x64_isel.FUnaryKind.sqrt))
                .{ .latency = cpu.fp_div_lat }
            else
                .{ .latency = cpu.fp_alu_lat },
            .fma => .{ .latency = cpu.fp_fma_lat },
            .yfma => .{ .latency = cpu.fp_fma_lat },
            .vfwide, .vfnarrow, .yfcvt, .vround, .vcvtt, .vcmpps, .yfcmp, .ysplat, .yperm => .{ .latency = cpu.vec_fp_lat },
            .vsqrt, .ysqrt => .{ .latency = cpu.fp_div_lat },
            .vmul8, .vmul32, .vmul64, .vsat => .{ .latency = cpu.vec_mul_lat },
            .ybin => if (ops.len > 3 and ops[3].kind == .imm_u64) switch (@as(x64_isel.YBinKind, @fromBackingInt(@intCast(ops[3].kind.imm_u64)))) {
                .divps, .divpd => .{ .latency = cpu.fp_div_lat },
                .mulps, .mulpd, .pmulld, .pmuludq, .pmullw, .pmaddwd, .psadbw => .{ .latency = cpu.vec_mul_lat },
                .addps, .subps, .addpd, .subpd => .{ .latency = cpu.vec_fp_lat },
                else => .{ .latency = cpu.vec_alu_lat },
            } else .{ .latency = cpu.vec_alu_lat },
            .vbin, .yblend, .vzero, .vneg, .vshift_imm, .yshift_imm, .vshift_var, .vmask, .vicmp, .vfcmp, .vselect, .vsat_imm, .vsplat, .vextract, .vinsert, .yshuffle, .ysplit, .yjoin, .vlanecopy, .vcanon_const, .vones16, .vconst => .{ .latency = cpu.vec_alu_lat },
            .mul_wide, .mul_high => .{ .latency = cpu.int_mul_lat },
            .load_in_stack, .store_out_stack, .store_in_stack, .guard, .divrem, .divrem_both, .div_step, .ovf, .sat, .sat_imm, .mfence, .xchg_store, .rmw_simple, .rmw_cas, .cmpxchg, .vextract_dyn, .vinsert_dyn, .vshuffle => .{ .barrier = true },
            .add_carry => .{ .latency = cpu.int_alu_lat, .reads_flags = true },
            else => .{ .latency = cpu.int_alu_lat },
        };
    }
};
const frame = @import("../targets/aarch64/frame.zig");
const emit = @import("../targets/aarch64/emit.zig");
const x64_abi = @import("../targets/x86_64/abi.zig");
const x64_codegen = @import("../targets/x86_64/codegen.zig");
const x64_isel = @import("../targets/x86_64/isel.zig");
const x64_mir_emit = @import("../targets/x86_64/mir_emit.zig");
const x64_vec_combines = @import("../targets/x86_64/vec_combines.zig");
const x64_narrow = @import("../targets/x86_64/narrow.zig");
const x64_mem_fold = @import("../targets/x86_64/mem_fold.zig");
const image = @import("../object/image.zig");
const macho = @import("../object/macho.zig");
const elf = @import("../object/elf.zig");
const coff = @import("../object/coff.zig");
const xcheck = @import("xcheck.zig");
const profile_mod = @import("../core/profile.zig");
const code_align = @import("../target/code_align.zig");

pub const AotOptions = struct {
    opt_level: u8 = 0,
    /// Forces the x86-64 per-value stack-slot backend (measurement/differential baseline only).
    x86_stack_backend: bool = false,
    /// ELF: the code goes into a shared library. Without effect on Mach-O and COFF, whose code always can.
    pic: bool = false,
    /// Tables from which debuggers and profilers read the callers of a function (`codegen/unwind.zig`).
    unwind_tables: bool = true,
    /// Source lines for debuggers (`codegen/lines.zig`), for functions with `loc`.
    line_tables: bool = true,
    /// Optional x86-64 backend counters, accumulated across calls (not owned).
    x86_stats: ?*X86MirStats = null,
    /// Optional compile-phase profile (M05P/P1.1), accumulated across calls (not owned).
    profile: ?*profile_mod.CompileProfile = null,
};

/// Per-module x86-64 backend counters (H04 evidence): which path compiled each function (the stack
/// path only runs when `x86_stack_backend` forces it) and how many spill stores/reloads the
/// allocator inserted.
pub const X86MirStats = struct {
    mir_functions: u32 = 0,
    stack_functions: u32 = 0,
    spill_stores: u32 = 0,
    spill_reloads: u32 = 0,
    /// Functions compiled again with `rbx` reserved (P6.R3).
    scratch_retries: u32 = 0,
};

pub const AotError = error{
    /// macOS gives thread-local storage no more than 16 bytes of alignment.
    UnsupportedTlsAlignment,
    ModuleNotVerified,
    UnsupportedTarget,
    UnsupportedInstruction,
    UnsupportedAbiSignature,
    UnsupportedTailCall,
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

/// The sections with unwind tables, made for the first function that needs them.
const UnwindSections = struct {
    eh_frame: ?u32 = null,
    compact: ?u32 = null,
    pdata: ?u32 = null,
    xdata: ?u32 = null,
    ranges: std.ArrayList(unwind.Range) = .empty,

    /// Stands for the start of `.xdata`; names in HIR do not begin with a dot.
    const xdata_name = ".xdata";

    fn add(self: *UnwindSections, img: *image.EncodedImage, pending: *std.ArrayList(PendingFixup), sym_map: *std.StringHashMap(u32), name: []const u8, t: *const unwind.Table, size: u32) AotError!void {
        const gpa = img.allocator;
        const format = img.target.object_format;
        if (format == .coff) {
            if (t.framed.eql(t.initial)) return;
            const xs = try ensureSection(img, &self.xdata, .xdata, ".xdata", 4);
            const ps = try ensureSection(img, &self.pdata, .pdata, ".pdata", 4);
            if (!sym_map.contains(xdata_name)) try sym_map.put(xdata_name, try img.addSymbol(.{ .name = xdata_name, .binding = .local, .section_index = xs }));
            self.ranges.clearRetainingCapacity();
            try unwind.windows(&img.sections.items[xs].bytes, &self.ranges, gpa, t, size);
            const main = self.ranges.items[0];
            for (self.ranges.items, 0..) |r, i| {
                const bytes = &img.sections.items[ps].bytes;
                try entry(gpa, pending, .pdata, bytes.items.len, name, r);
                try bytes.appendNTimes(gpa, 0, 12);
                if (i > 0) try entry(gpa, pending, .xdata, r.info + 4, name, main);
            }
            return;
        }
        var code: u32 = unwind.compact_dwarf;
        if (format == .macho) {
            code = unwind.compact(t);
            const bytes = &img.sections.items[try ensureSection(img, &self.compact, .compact_unwind, "__compact_unwind", 8)].bytes;
            try pending.append(gpa, .{ .section_kind = .compact_unwind, .offset = bytes.items.len, .kind = .abs64, .symbol_name = name });
            var e: [32]u8 = @splat(0); // start, size, encoding; no personality, no language data
            std.mem.writeInt(u32, e[8..12], size, .little);
            std.mem.writeInt(u32, e[12..16], code, .little);
            try bytes.appendSlice(gpa, &e);
        }
        if (code != unwind.compact_dwarf) return;
        const wide = format == .macho;
        const bytes = &img.sections.items[try ensureSection(img, &self.eh_frame, .eh_frame, "__eh_frame", 8)].bytes;
        const at = try unwind.dwarf(bytes, gpa, t, size, wide);
        try pending.append(gpa, .{ .section_kind = .eh_frame, .offset = at, .kind = if (wide) .pcrel64 else .pcrel32, .symbol_name = name });
    }

    /// A `RUNTIME_FUNCTION`: start, end and `UNWIND_INFO`.
    fn entry(gpa: std.mem.Allocator, pending: *std.ArrayList(PendingFixup), kind: image.SectionKind, at: u64, name: []const u8, r: unwind.Range) !void {
        for ([_][]const u8{ name, name, xdata_name }, [_]u32{ r.start, r.end, r.info }, 0..) |sym, addend, i|
            try pending.append(gpa, .{ .section_kind = kind, .offset = at + 4 * i, .kind = .image_rel32, .symbol_name = sym, .addend = addend });
    }
};

fn addStackMap(img: *image.EncodedImage, sec: *?u32, refs: *std.ArrayList(stack_map.Ref), name: []const u8, t: *const stack_map.Table) !void {
    const i = try ensureSection(img, sec, .stack_map, "__hadron_gcmap", 4);
    try stack_map.add(&img.sections.items[i].bytes, refs, img.allocator, name, t);
}

/// Puts the line tables into sections of their own.
fn addLineTables(img: *image.EncodedImage, sym_map: *std.StringHashMap(u32), text: u32, unit: *line_tables.Unit) !void {
    try unit.finish(img.sections.items[text].bytes.items.len);
    if (!unit.started) return;
    const is_elf = img.target.object_format == .elf;
    var secs: std.enums.EnumArray(line_tables.Section, ?u32) = .initFill(null);
    inline for (.{ .line, .info, .abbrev, .codeview }, .{ image.SectionKind.debug_line, .debug_info, .debug_abbrev, .codeview }, .{ "__debug_line", "__debug_info", "__debug_abbrev", ".debug$S" }) |s, kind, name| {
        const from = &@field(unit, @tagName(s));
        if (from.items.len > 0) {
            const i = try img.addSection(kind, name, if (kind == .codeview) 4 else 1);
            try img.sections.items[i].bytes.appendSlice(img.allocator, from.items);
            secs.set(s, i);
        }
    }
    var starts: std.enums.EnumArray(line_tables.Section, ?u32) = .initFill(null);
    for (unit.refs.items) |r| {
        // The debug sections of a Mach-O object stay in it, each the only one of its kind.
        if (r.symbol == null and !is_elf) continue;
        const target = if (r.symbol) |name| sym_map.get(name).? else starts.get(r.to) orelse blk: {
            const i = try img.addSymbol(.{ .name = if (r.to == .line) ".debug_line" else ".debug_abbrev", .binding = .local, .section_index = secs.get(r.to).? });
            starts.set(r.to, i);
            break :blk i;
        };
        try img.addFixup(.{ .section_index = secs.get(r.section).?, .offset = r.offset, .target_symbol = target, .kind = switch (r.kind) {
            .address => .abs64,
            .section_offset => if (r.symbol == null) .section_off32 else .x86_64_secrel32,
            .section_index => .section_index16,
        } });
    }
}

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

/// C compilers on x86-64 assume more than the alignment of the type for a global of another object, and use
/// instructions that fault without it: 16 for an array of 16 bytes or more (System V ABI 3.1.2), on Windows
/// up to 16 by the size of whatever it is.
fn cAlignOfGlobal(target: target_mod.Target, ty: types.TypeData, size: u64) u32 {
    if (target.arch != .x86_64) return 1;
    if (target.object_format == .coff) return if (size >= 64) 16 else if (size >= 8) 8 else if (size >= 2) 4 else 1;
    return if (ty == .array and size >= 16) 16 else 1;
}

test "exported globals have the alignment that C assumes" {
    const linux = try target_mod.Target.fromTriple("x86_64-unknown-linux-gnu");
    const windows = try target_mod.Target.fromTriple("x86_64-pc-windows-msvc");
    const arm = try target_mod.Target.fromTriple("aarch64-unknown-linux-gnu");
    const array: types.TypeData = .{ .array = .{ .len = 1, .elem = types.TypePool.i64_id } };
    // From clang 23: the alignment of `extern` declarations.
    for ([_]struct { types.TypeData, u64, u32, u32 }{ .{ array, 8, 1, 8 }, .{ array, 16, 16, 8 }, .{ array, 64, 16, 16 }, .{ .i64, 8, 1, 8 }, .{ .i64, 64, 1, 16 } }) |c| {
        try std.testing.expectEqual(c[2], cAlignOfGlobal(linux, c[0], c[1]));
        try std.testing.expectEqual(c[3], cAlignOfGlobal(windows, c[0], c[1]));
        try std.testing.expectEqual(@as(u32, 1), cAlignOfGlobal(arm, c[0], c[1]));
    }
}

/// True when a global initializer contains a symbol address (directly or in an aggregate).
fn initHasAddress(mod: *const module_mod.Module, gi: module_mod.GlobalInit) bool {
    return switch (gi) {
        .zero, .scalar => false,
        .addr_sym => true,
        .aggregate => |agg| blk: {
            for (agg.elements.slice(module_mod.GlobalInit, mod.global_init_pool.items)) |sub| {
                if (initHasAddress(mod, sub)) break :blk true;
            }
            break :blk false;
        },
    };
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
        .addr_sym => |a| {
            const sym_name = mod.symbols.resolve(a.sym) orelse return error.InvalidGlobalInitializer;
            const off: u64 = @intCast(out.items.len);
            try out.appendNTimes(allocator, 0, @intCast(tl.size));
            if (tl.size != 8) return error.InvalidGlobalInitializer;
            try pending.append(allocator, .{
                .section_kind = sec_kind,
                .offset = off,
                .kind = .abs64,
                .symbol_name = sym_name,
                .addend = a.offset,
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
    var tdata_sec: ?u32 = null;
    var tbss_sec: ?u32 = null;
    var tvars_sec: ?u32 = null;
    var uw: UnwindSections = .{};
    defer uw.ranges.deinit(allocator);
    var map_sec: ?u32 = null;
    var map_refs: std.ArrayList(stack_map.Ref) = .empty;
    defer map_refs.deinit(allocator);
    var unit: line_tables.Unit = .{ .allocator = allocator, .mod = mod, .format = if (target.object_format == .coff) .codeview else .dwarf };
    defer unit.deinit();
    var tlv_names: std.heap.ArenaAllocator = .init(allocator);
    defer tlv_names.deinit();

    var sym_map = std.StringHashMap(u32).init(allocator);
    defer sym_map.deinit();

    var pending = std.ArrayList(PendingFixup).empty;
    defer pending.deinit(allocator);

    // 1. Emit globals into .rodata / .data / .bss or record .extern_undef.
    for (mod.globals.items) |g| {
        const sym_name = mod.symbols.resolve(g.name) orelse return error.InvalidSymbol;
        const tls = g.attrs.is_tls;
        // On Mach-O the variable is a descriptor, and what a thread starts with has a name of its own.
        const tlv = tls and target.object_format == .macho and !g.is_extern;
        const name = if (tlv) try std.fmt.allocPrint(tlv_names.allocator(), "{s}$tlv$init", .{sym_name}) else sym_name;
        if (g.is_extern) {
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .is_tls = tls,
                .binding = .extern_undef,
            });
            try sym_map.put(name, sym_idx);
            continue;
        }

        const tl = layout_mod.layoutOf(target, &mod.types, g.ty) catch return error.LayoutOverflow;
        const c_align = if (g.attrs.is_export) cAlignOfGlobal(target, mod.types.get(g.ty).?, tl.size) else 1;
        const g_align = @max(tl.@"align", g.attrs.align_bytes orelse 1, c_align);
        const binding: image.SymbolBinding = if (g.attrs.is_export and !tlv) .global else .local;
        if (tlv) {
            if (g_align > 16) return error.UnsupportedTlsAlignment;
            const sec_idx = try ensureSection(&img, &tvars_sec, .tvars, "__thread_vars", 8);
            const bytes = &img.sections.items[sec_idx].bytes;
            const at = bytes.items.len;
            try bytes.appendNTimes(allocator, 0, 24);
            try pending.append(allocator, .{ .section_kind = .tvars, .offset = at, .kind = .abs64, .symbol_name = "_tlv_bootstrap" });
            try pending.append(allocator, .{ .section_kind = .tvars, .offset = at + 16, .kind = .abs64, .symbol_name = name });
            try sym_map.put(sym_name, try img.addSymbol(.{
                .name = sym_name,
                .binding = if (g.attrs.is_export) .global else .local,
                .is_tls = true,
                .section_index = sec_idx,
                .offset = at,
                .size = 24,
            }));
        }

        const is_zero = (g.init == null or g.init.? == .zero) and !(tls and target.object_format == .coff);
        if (is_zero) {
            const sec_idx = if (tls) try ensureSection(&img, &tbss_sec, .tbss, "__thread_bss", g_align) else try ensureSection(&img, &bss_sec, .bss, "__bss", g_align);
            const cur = img.sections.items[sec_idx].zero_fill_size;
            const aligned = (cur + g_align - 1) & ~(@as(u64, g_align) - 1);
            img.sections.items[sec_idx].zero_fill_size = aligned + tl.size;
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .binding = binding,
                .is_tls = tls,
                .section_index = sec_idx,
                .offset = aligned,
                .size = tl.size,
            });
            try sym_map.put(name, sym_idx);
        } else {
            // A readonly initializer holding symbol addresses needs load-time absolute relocations;
            // in a read-only section they become text relocations, which PIE links reject
            // (ld64: "illegal text-relocations", lld: relocation in read-only section). Such
            // globals go to the data section: HIR `readonly` still forbids writes, only the page
            // protection differs (an RELRO/`__DATA_CONST` section is a later refinement).
            const ro_ok = g.attrs.is_readonly and !initHasAddress(mod, g.init orelse .zero);
            const sec_kind: image.SectionKind = if (tls) .tdata else if (ro_ok) .rodata else .data;
            const sec_ptr = if (tls) &tdata_sec else if (sec_kind == .rodata) &rodata_sec else &data_sec;
            const sec_name = if (tls) "__thread_data" else if (sec_kind == .rodata) "__const" else "__data";
            const sec_idx = try ensureSection(&img, sec_ptr, sec_kind, sec_name, g_align);
            const sec = &img.sections.items[sec_idx];
            const sym_off = try padArrayList(&sec.bytes, allocator, g_align);
            try emitGlobalInitializer(allocator, target, mod, g.ty, g.init orelse .zero, sec_kind, &sec.bytes, &pending);
            const sym_idx = try img.addSymbol(.{
                .name = name,
                .binding = binding,
                .is_tls = tls,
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

        const calign = code_align.forTarget(target, opts.opt_level);
        const text_align: u32 = calign.function_align;
        const sec_idx = try ensureSection(&img, &text_sec, .text, "__text", text_align);
        if (target.arch == .aarch64) {
            // A third spill scratch, and two more, only for a function that runs out.
            var regs = RegInfo.forTargetTwoScratch(target);
            var emitted = while (true) {
                break compileA64(allocator, target, features, mod, func, opts, regs) catch |err| {
                    if (err != error.ScratchExhausted or regs.n_gpr_scratch == 5) return err;
                    regs = if (regs.n_gpr_scratch == 2) RegInfo.forTarget(target) else RegInfo.forTargetManyScratch(target);
                    continue;
                };
            };
            defer emitted.deinit();

            const sec = &img.sections.items[sec_idx];
            sec.align_bytes = @max(sec.align_bytes, emitted.align_bytes);
            try appendCompiledFunction(
                allocator,
                &img,
                &sym_map,
                &pending,
                sec_idx,
                name,
                func.attrs.is_export,
                emitted.align_bytes,
                emitted.code,
                emitted.fixups,
            );
            if (opts.unwind_tables) try uw.add(&img, &pending, &sym_map, name, &emitted.unwind, @intCast(emitted.code.len));
            if (emitted.stack_map.points.items.len > 0) try addStackMap(&img, &map_sec, &map_refs, name, &emitted.stack_map);
            if (opts.line_tables) if (emitted.lines) |*t| try unit.add(name, func, t, @intCast(emitted.code.len));
        } else {
            var emitted = try compileX86Function(allocator, target, features.x86_64, mod, func, opts, opts.x86_stats);
            defer emitted.deinit();
            if (opts.profile) |p| {
                p.functions += 1;
                p.code_bytes += emitted.code.len;
            }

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
            if (opts.unwind_tables) if (emitted.unwind) |*t| try uw.add(&img, &pending, &sym_map, name, t, @intCast(emitted.code.len));
            if (emitted.stack_map) |*t| if (t.points.items.len > 0) try addStackMap(&img, &map_sec, &map_refs, name, t);
            if (opts.line_tables) if (emitted.lines) |*t| try unit.add(name, func, t, @intCast(emitted.code.len));
        }
    }
    for (map_refs.items) |r| try img.addFixup(.{ .section_index = map_sec.?, .offset = r.offset, .kind = .pcrel32, .target_symbol = sym_map.get(r.symbol).?, .addend = r.addend });

    const m_fin = profile_mod.begin(opts.profile);
    defer m_fin.end(.image_finalize);
    // 3. Resolve all pending fixups (lazily declaring implicit runtime helpers like memcpy/memmove/memset).
    for (pending.items) |pf| {
        const sec_idx: u32 = switch (pf.section_kind) {
            .text => text_sec.?,
            .rodata => rodata_sec.?,
            .data => data_sec.?,
            .tdata => tdata_sec.?,
            .tvars => tvars_sec.?,
            .eh_frame => uw.eh_frame.?,
            .compact_unwind => uw.compact.?,
            .pdata => uw.pdata.?,
            .xdata => uw.xdata.?,
            .bss, .tbss, .debug_line, .debug_info, .debug_abbrev, .codeview, .stack_map => unreachable,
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

    if (unit.started) try addLineTables(&img, &sym_map, text_sec.?, &unit);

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
        // Some instruction may need a third spill scratch (`rbx`), rarely five: reserve them for that
        // function only.
        for ([_]RegInfo{ RegInfo.forTargetTwoScratch(target), RegInfo.forTarget(target) }) |ri| {
            return compileX86Mir(allocator, target, features, mod, func, opts, stats, ri) catch |err| {
                if (err != error.ScratchExhausted) return err;
                if (stats) |st| st.scratch_retries += 1;
                continue;
            };
        }
        return compileX86Mir(allocator, target, features, mod, func, opts, stats, RegInfo.forTargetManyScratch(target));
    }
    if (opts.pic and target.object_format == .elf) return error.UnsupportedInstruction;
    if (stats) |st| st.stack_functions += 1;
    return x64_codegen.compileFunction(allocator, target, features, mod, func);
}

/// The first function with a `tailcall` that the target cannot carry out. For diagnostics.
pub fn refusedTailCall(allocator: std.mem.Allocator, target: target_mod.Target, features: features_mod.TargetFeatures, mod: *const module_mod.Module) ids.SymbolId {
    for (mod.functions.items) |*f| {
        if (f.is_declaration) continue;
        if (target.arch == .aarch64) {
            var mf = selector.selectFunctionWith(allocator, target, features.aarch64, mod, f, .{}) catch |err| if (err == error.UnsupportedTailCall) return f.name else continue;
            mf.deinit();
        } else {
            var mf = x64_isel.selectFunctionWith(allocator, target, features.x86_64, mod, f, .{}) catch |err| if (err == error.UnsupportedTailCall) return f.name else continue;
            mf.deinit();
        }
    }
    return .invalid;
}

/// AArch64 selection, MIR combines and register allocation of one function over `regs`.
fn selectA64(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    opts: AotOptions,
    regs: RegInfo,
) !struct { mir.MFunction, regalloc.RegAllocResult } {
    const m_isel = profile_mod.begin(opts.profile);
    var mf = try selector.selectFunctionWith(allocator, target, features.aarch64, mod, func, .{
        .min_table_cases = if (opts.opt_level == 2 or opts.opt_level == 3) 10 else switch_lower.table_min_cases,
        .default_nan = opts.opt_level == 2 or opts.opt_level == 3,
        .shared = opts.pic and target.object_format == .elf,
    });
    errdefer mf.deinit();
    m_isel.end(.isel);
    if (opts.profile) |p| p.mir_insts += mf.insts.items.len;

    if (opts.opt_level >= 1) {
        const m_comb = profile_mod.begin(opts.profile);
        _ = try copy_prop.run(allocator, &mf);
        _ = try aarch64_combines.run(allocator, &mf, opts.opt_level != 1);
        // A chain reads up to eight registers: not in a function that ran out of spill scratches.
        if (regs.n_gpr_scratch < 5) _ = try aarch64_combines.foldChains(allocator, &mf);
        _ = try aarch64_combines.foldZeros(allocator, &mf);
        _ = try aarch64_combines.foldSplats(allocator, &mf);
        if (opts.opt_level >= 2) _ = try aarch64_combines.foldAddresses(allocator, &mf);
        if (opts.opt_level >= 2) _ = try aarch64_combines.foldDoubles(allocator, &mf);
        if (opts.opt_level >= 2) _ = try aarch64_combines.foldCounts(allocator, &mf, true);
        if (opts.opt_level >= 2) _ = try const_hoist.run(allocator, target.arch, &mf, &.{ @backingInt(selector.AArch64Op.add_imm64), @backingInt(selector.AArch64Op.sub_imm64) }, &.{});
        m_comb.end(.mir_combine);
    }
    {
        // P3.1: one linear scan, cheap enough for O0 as well.
        const m_fuse = profile_mod.begin(opts.profile);
        _ = try branch_fuse.run(allocator, &mf, A64FusePolicy{ .fp_selects = regs.n_gpr_scratch < 5 });
        if (opts.opt_level >= 2) _ = try aarch64_combines.foldCounts(allocator, &mf, false);
        if (opts.opt_level >= 1) _ = try aarch64_combines.foldSelectArms(allocator, &mf);
        if (opts.opt_level >= 1) try shrink_wrap.split(allocator, &mf);
        m_fuse.end(.mir_combine);
    }
    const strategy: regalloc.AllocStrategy = if (opts.opt_level >= 1) .priority_backtracking else .linear_scan; // P6.C3
    var file = regs;
    file.leave_wanted = opts.opt_level > 3; // less code; no measurable speed
    const m_ra = profile_mod.begin(opts.profile);
    const alloc_res = try regalloc.allocateWithRegs(allocator, target, file, &mf, strategy);
    m_ra.end(.regalloc);
    return .{ mf, alloc_res };
}

/// One AArch64 function from verified HIR to machine code with the given register set.
fn compileA64(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    opts: AotOptions,
    regs: RegInfo,
) !emit.EmittedFunction {
    var mf, const alloc_res = try selectA64(allocator, target, features, mod, func, opts, regs);
    defer mf.deinit();
    mf.third_scratch_lent = regs.n_gpr_scratch < 3;
    if (opts.opt_level >= 1) {
        const m_pp = profile_mod.begin(opts.profile);
        _ = mir_peephole.run(&mf, mir_peephole.DefaultPolicy{});
        _ = try jump_thread.run(allocator, &mf, true, opts.opt_level == 2 or opts.opt_level == 3);
        // ip0 (x16) and ip1 may be needed by the epilogue, x30 is restored by it.
        _ = try tail_call.run(allocator, &mf, a64_abi.caller_saved_gpr_mask & ~@as(u32, 7 << 16 | 1 << 30));
        if (opts.opt_level > 3 and try tail_merge.run(allocator, &mf) > 0) _ = try jump_thread.run(allocator, &mf, false, false);
        m_pp.end(.mir_combine);
    } else if (mf.has_tail_calls) _ = try tail_call.run(allocator, &mf, 0);
    if (tail_call.missed(&mf)) return error.UnsupportedTailCall;
    if (opts.opt_level == 2 or opts.opt_level == 3) {
        const m_sched = profile_mod.begin(opts.profile);
        const cpu = cost_mod.CpuModel.forTune(target.arch, features.aarch64.tune);
        _ = mir_sched.run(&mf, &regs, cpu, A64SchedPolicy{});
        m_sched.end(.mir_combine);
    }
    _ = carry_link.run(&mf, A64LinkPolicy{});
    const m_emit = profile_mod.begin(opts.profile);
    const flayout = try frame.buildFrameLayout(&mf, alloc_res, false);
    mf.shared = opts.pic and target.object_format == .elf;
    const emitted = try emit.emitFunction(allocator, mod, &mf, &flayout, code_align.forTune(target, features.aarch64.tune, opts.opt_level));
    m_emit.end(.emit);
    if (opts.profile) |p| {
        p.functions += 1;
        p.code_bytes += emitted.code.len;
        p.spill_stores += alloc_res.store_count;
        p.spill_reloads += alloc_res.reload_count;
        p.moves_coalesced += alloc_res.moves_coalesced;
        p.moves_left += alloc_res.moves_left;
    }
    return emitted;
}

fn compileX86Mir(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.X86_64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    opts: AotOptions,
    stats: ?*X86MirStats,
    ri: RegInfo,
) AotError!x64_codegen.EmittedX64Function {
    if (!features.sse2) return error.UnsupportedInstruction; // x86-64 floating point and vectors use SSE2
    const m_isel = profile_mod.begin(opts.profile);
    var mf = x64_isel.selectFunctionWith(allocator, target, features, mod, func, .{ .size = opts.opt_level > 3, .shared = opts.pic and target.object_format == .elf, .wide_forms = ri.n_gpr_scratch < 5, .speed = opts.opt_level == 2 or opts.opt_level == 3 }) catch |err| switch (err) {
        error.MirUnsupported => return error.UnsupportedInstruction,
        else => |e| return e,
    };
    defer mf.deinit();
    m_isel.end(.isel);
    if (opts.opt_level >= 1) {
        const m_comb = profile_mod.begin(opts.profile);
        _ = try x64_narrow.run(allocator, &mf);
        _ = try copy_prop.run(allocator, &mf);
        _ = try x64_vec_combines.run(allocator, &mf, features);
        _ = try mir_dce.removeDeadConstDefs(allocator, &mf, &.{ @backingInt(x64_isel.X86Op.vsplat), @backingInt(x64_isel.X86Op.ysplat) });
        if (opts.opt_level >= 2) _ = try const_hoist.run(allocator, target.arch, &mf, &.{}, if (opts.opt_level <= 3) &.{ @backingInt(x64_isel.X86Op.fconst), @backingInt(x64_isel.X86Op.vconst) } else &.{});
        m_comb.end(.mir_combine);
    }
    {
        // P3.1: one linear scan, cheap enough for O0 as well.
        const m_fuse = profile_mod.begin(opts.profile);
        _ = try branch_fuse.run(allocator, &mf, X64FusePolicy{ .fp_selects = ri.n_gpr_scratch < 5 });
        if (opts.opt_level >= 1) try shrink_wrap.split(allocator, &mf);
        m_fuse.end(.mir_combine);
    }
    const strategy: regalloc.AllocStrategy = if (opts.opt_level >= 1) .priority_backtracking else .linear_scan; // P6.C3
    var file = ri;
    file.leave_wanted = opts.opt_level > 3; // less code; no measurable speed
    const m_ra = profile_mod.begin(opts.profile);
    const res = try regalloc.allocateWithRegs(allocator, target, file, &mf, strategy);
    m_ra.end(.regalloc);
    if (opts.opt_level >= 1) {
        const m_pp = profile_mod.begin(opts.profile);
        _ = mir_peephole.run(&mf, mir_peephole.DefaultPolicy{});
        _ = try jump_thread.run(allocator, &mf, true, opts.opt_level == 2 or opts.opt_level == 3);
        _ = try tail_call.run(allocator, &mf, ri.caller_saved_gpr);
        if (opts.opt_level > 3 and try tail_merge.run(allocator, &mf) > 0) _ = try jump_thread.run(allocator, &mf, false, false);
        m_pp.end(.mir_combine);
    } else if (mf.has_tail_calls) _ = try tail_call.run(allocator, &mf, 0);
    if (tail_call.missed(&mf)) return error.UnsupportedTailCall;
    if (opts.opt_level == 2 or opts.opt_level == 3) {
        const m_sched = profile_mod.begin(opts.profile);
        const cpu = cost_mod.CpuModel.forTune(target.arch, features.tune);
        _ = mir_sched.run(&mf, &res.regs, cpu, X64SchedPolicy{});
        m_sched.end(.mir_combine);
    }
    _ = carry_link.run(&mf, X64LinkPolicy{ .min_size = opts.opt_level == 5 });
    if (opts.opt_level >= 1) {
        const m_fold = profile_mod.begin(opts.profile);
        _ = try x64_mem_fold.run(allocator, &mf);
        m_fold.end(.mir_combine);
    }
    if (opts.profile) |p| {
        p.mir_insts += mf.insts.items.len;
        p.spill_stores += res.store_count;
        p.spill_reloads += res.reload_count;
        p.moves_coalesced += res.moves_coalesced;
        p.moves_left += res.moves_left;
    }
    const m_emit = profile_mod.begin(opts.profile);
    defer m_emit.end(.emit);
    mf.shared = opts.pic and target.object_format == .elf;
    const emitted = x64_mir_emit.emitFunction(allocator, target, mod, &mf, code_align.forTarget(target, opts.opt_level), features.avx) catch |err| switch (err) {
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
    const m_obj = profile_mod.begin(opts.profile);
    defer m_obj.end(.object_write);
    return writeObjectFromImage(allocator, &img);
}

/// Writes an already encoded image as a relocatable object in its target's object format.
pub fn writeObjectFromImage(allocator: std.mem.Allocator, img: *const image.EncodedImage) AotError![]u8 {
    return switch (img.target.object_format) {
        .macho => try macho.writeObject(allocator, img),
        .elf => try elf.writeObject(allocator, img),
        .coff => try coff.writeObject(allocator, img),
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
    // Grow in steps of 1/8, not 1/2: while the text moves, both copies count towards the peak heap,
    // and this is the largest buffer of a module.
    const need = sec.bytes.items.len + code.len + text_align;
    if (sec.bytes.capacity < need) try sec.bytes.ensureTotalCapacityPrecise(allocator, need + need / 8);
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
        \\func @f16_roundtrip(%h_bits: i16 [zeroext]) -> i16 [zeroext] [cc(c), export] {
        \\entry:
        \\    %h = bitcast.f16 %h_bits
        \\    %d = fpext.f64 %h
        \\    %h2 = fptrunc.f16 %d
        \\    %out = bitcast.i16 %h2
        \\    ret %out
        \\}
        \\
        \\func @bf16_from_f64_bits(%d: f64) -> i16 [zeroext] [cc(c), export] {
        \\entry:
        \\    %bf = fptrunc.bf16 %d
        \\    %bits = bitcast.i16 %bf
        \\    ret %bits
        \\}
        \\
        \\func @half_to_bf16_bits(%h_bits: i16 [zeroext]) -> i16 [zeroext] [cc(c), export] {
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
        \\func @i128_and_bf16(%pout: ptr<host>, %pa: ptr<host>, %pb: ptr<host>, %bf_bits: i16 [zeroext]) -> i16 [zeroext] [cc(c), export] {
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
    // drivers) and SLP; Os/Oz keep SLP but never duplicate loops; O1 vectorizes loops without SLP (P6.R12).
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
                try std.testing.expectEqual(@as(u32, if (lvl == .os) 5 else 0), pm.loops_vectorized);
                try std.testing.expect(pm.slp_groups >= 1);
            },
            else => {
                try std.testing.expect(pm.loops_vectorized >= 6);
                try std.testing.expectEqual(@as(u32, 0), pm.slp_groups);
                try std.testing.expect(m.requires_simd);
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
        .{ .mod = &level_mods[0], .opt = 1, .obj = "v06_o1.o", .exe = "v06_o1", .vector_loops = true },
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

    // x86-64: SSE4.1 profile lowers everything; NaNs are found with cmpunordps/ucomis and
    // fixed out of line (pslld builds the canonical NaN from the lane mask). Baseline (SSE2) rejects exact rounding instead of miscompiling.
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
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "pslld") != null);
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
        for ([_][]const u8{ "-O0", "-O2" }) |drv_opt| {
            const cc = try std.process.run(alloc, io, .{
                .argv = &.{ "/usr/bin/cc", "-std=c11", drv_opt, "-ffp-contract=off", "driver.c", "nan.o", "-o", "nan_bin" },
                .cwd = .{ .dir = tmp.dir },
            });
            defer alloc.free(cc.stdout);
            defer alloc.free(cc.stderr);
            if (!(cc.term == .exited and cc.term.exited == 0)) std.debug.print("cc {s} stderr: {s}\n", .{ drv_opt, cc.stderr });
            try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
            const run = try std.process.run(alloc, io, .{ .argv = &.{"./nan_bin"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run.stdout);
            defer alloc.free(run.stderr);
            if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("nan ({s}): {s}\n", .{ drv_opt, run.stdout });
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
            try std.testing.expect(std.mem.indexOf(u8, run.stdout, ", 0 failures") != null);
        }
    }
}

test "M05P/P3.2 immediates and addressing modes: native Apple Silicon oracle at O0-O3, folded x86-64/AArch64 forms" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/addr_imm.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/addr_imm_driver.c", alloc, .limited(1 << 20));
    defer alloc.free(driver);

    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    // Every P0 target compiles the fixture at every level (x86-64 execution runs through xcheck).
    for ([_]target_mod.Target{ .x86_64_linux, .x86_64_windows, .aarch64_linux }) |t| {
        for ([_]pipeline.OptLevel{ .o0, .o2 }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            try std.testing.expect(obj.len > 128);
        }
    }
    if (builtin.os.tag != .macos) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    // x86-64 O2: indexed and displaced operands are folded, strides without a SIB scale are not.
    {
        const x64 = target_mod.Target.x86_64_linux;
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(x64);
        _ = try pipeline.runWithFeatures(alloc, &m, x64, feats, .o2, null);
        const obj = try compileModuleToObjectWithOptions(alloc, x64, feats, &m, .{ .opt_level = 2 });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "x.o", .data = obj });
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "-M", "intel", "x.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        for ([_][]const u8{ "qword ptr [rdi + 8*rsi]", "word ptr [rdi + 2*rsi]", "dword ptr [rdi + 4*rsi]", "qword ptr [rdi + rsi]", "qword ptr [rdi - 0x8]", "lea\trax, [rdi + 8*rsi]", "lea\trax, [rdi + 0x1000]", "cmp\trdi, -0x1001" }) |needle| {
            if (std.mem.indexOf(u8, od.stdout, needle) == null) {
                std.debug.print("missing x86-64 form: {s}\n", .{needle});
                return error.TestUnexpectedResult;
            }
        }
    }

    if (builtin.cpu.arch != .aarch64) return;
    const mac = target_mod.Target.aarch64_macos;
    try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3 }) |lvl| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(mac);
        _ = try pipeline.runWithFeatures(alloc, &m, mac, feats, lvl, null);
        const obj = try compileModuleToObjectWithOptions(alloc, mac, feats, &m, .{ .opt_level = @backingInt(lvl) });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "a.o", .data = obj });
        for ([_][]const u8{ "-O0", "-O2" }) |drv_opt| {
            const cc = try std.process.run(alloc, io, .{
                .argv = &.{ "/usr/bin/cc", "-std=c11", drv_opt, "-ffp-contract=off", "driver.c", "a.o", "-o", "a_bin" },
                .cwd = .{ .dir = tmp.dir },
            });
            defer alloc.free(cc.stdout);
            defer alloc.free(cc.stderr);
            if (!(cc.term == .exited and cc.term.exited == 0)) std.debug.print("cc {s} stderr: {s}\n", .{ drv_opt, cc.stderr });
            try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
            const run = try std.process.run(alloc, io, .{ .argv = &.{"./a_bin"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run.stdout);
            defer alloc.free(run.stderr);
            if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("addr_imm ({s}): {s}\n", .{ drv_opt, run.stdout });
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
            try std.testing.expect(std.mem.indexOf(u8, run.stdout, ", 0 failures") != null);
        }
        if (lvl != .o2) continue;
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "a.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        for ([_][]const u8{ "ldr\tx0, [x0, x1, lsl #3]", "ldrh\tw0, [x0, x1, lsl #1]", "ldr\tq0, [x0, x1, lsl #4]", "ldr\tx0, [x0, x1]", "ldr\tx0, [x0, #0x7ff8]", "add\tx0, x0, #0x1, lsl #12", "add\tx0, x0, x1, lsl #4" }) |needle| {
            if (std.mem.indexOf(u8, od.stdout, needle) == null) {
                std.debug.print("missing AArch64 form: {s}\n", .{needle});
                return error.TestUnexpectedResult;
            }
        }
    }
}

test "M05P/P3.1 compare/branch and compare/select fusion: native Apple Silicon oracle at O0-O3, fused x86-64/AArch64 forms" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/cmp_branch.hir", alloc, .limited(1 << 22));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/cmp_branch_driver.c", alloc, .limited(1 << 22));
    defer alloc.free(driver);

    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    for ([_]target_mod.Target{ .x86_64_linux, .x86_64_windows, .aarch64_linux }) |t| {
        for ([_]pipeline.OptLevel{ .o0, .o2 }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            try std.testing.expect(obj.len > 128);
        }
    }
    if (builtin.os.tag != .macos) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    {
        const x64 = target_mod.Target.x86_64_linux;
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(x64);
        _ = try pipeline.runWithFeatures(alloc, &m, x64, feats, .o2, null);
        const obj = try compileModuleToObjectWithOptions(alloc, x64, feats, &m, .{ .opt_level = 2 });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "x.o", .data = obj });
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "-M", "intel", "x.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        for ([_][]const u8{ "cmp\tdil, sil", "test\tedi, edi", "cmovg\trax, rsi", "cmp\trdi, -0x1" }) |needle| {
            if (std.mem.indexOf(u8, od.stdout, needle) == null) {
                std.debug.print("missing x86-64 form: {s}\n", .{needle});
                return error.TestUnexpectedResult;
            }
        }
    }

    if (builtin.cpu.arch != .aarch64) return;
    const mac = target_mod.Target.aarch64_macos;
    try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3 }) |lvl| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(mac);
        _ = try pipeline.runWithFeatures(alloc, &m, mac, feats, lvl, null);
        const obj = try compileModuleToObjectWithOptions(alloc, mac, feats, &m, .{ .opt_level = @backingInt(lvl) });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "c.o", .data = obj });
        for ([_][]const u8{ "-O0", "-O2" }) |drv_opt| {
            const cc = try std.process.run(alloc, io, .{
                .argv = &.{ "/usr/bin/cc", "-std=c11", drv_opt, "-ffp-contract=off", "driver.c", "c.o", "-o", "c_bin" },
                .cwd = .{ .dir = tmp.dir },
            });
            defer alloc.free(cc.stdout);
            defer alloc.free(cc.stderr);
            if (!(cc.term == .exited and cc.term.exited == 0)) std.debug.print("cc {s} stderr: {s}\n", .{ drv_opt, cc.stderr });
            try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
            const run = try std.process.run(alloc, io, .{ .argv = &.{"./c_bin"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run.stdout);
            defer alloc.free(run.stderr);
            if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("cmp_branch ({s}): {s}\n", .{ drv_opt, run.stdout[0..@min(run.stdout.len, 4000)] });
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
            try std.testing.expect(std.mem.indexOf(u8, run.stdout, ", 0 failures") != null);
        }
        if (lvl != .o2) continue;
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "c.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        for ([_][]const u8{ "b.ge\t", "b.lo\t", "cbnz\tx0,", "cbz\tw0,", "csel\tx0, x1, x0, ls" }) |needle| {
            if (std.mem.indexOf(u8, od.stdout, needle) == null) {
                std.debug.print("missing AArch64 form: {s}\n", .{needle});
                return error.TestUnexpectedResult;
            }
        }
    }
}

test "M05P AArch64 constant shifts: immediate LSL/LSR/ASR without a range check at O0-Oz; out-of-range constants still trap" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/shift_imm.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/shift_imm_driver.c", alloc, .limited(1 << 20));
    defer alloc.free(driver);
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    // The fixture's 12 out-of-range functions keep one `brk #1` each; the 65 in-range ones none
    // (every target, every level; byte scan of the object, no host tools needed).
    const brk1 = [_]u8{ 0x20, 0x00, 0x20, 0xd4 };
    const levels = [_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz };
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const native = builtin.os.tag == .macos and builtin.cpu.arch == .aarch64;
    if (native) try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux }) |t| {
        for (levels) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            var brks: usize = 0;
            var i: usize = 0;
            while (i + 4 <= obj.len) : (i += 4) {
                if (std.mem.eql(u8, obj[i..][0..4], &brk1)) brks += 1;
            }
            try std.testing.expectEqual(@as(usize, 12), brks);
            if (!native or t.os != .macos) continue;

            try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
            for ([_][]const u8{ "-O0", "-O2" }) |drv_opt| {
                const cc = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/cc", "-std=c11", drv_opt, "-ffp-contract=off", "driver.c", "m.o", "-o", "m_bin" }, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(cc.stdout);
                defer alloc.free(cc.stderr);
                try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
                const run = try std.process.run(alloc, io, .{ .argv = &.{"./m_bin"}, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(run.stdout);
                defer alloc.free(run.stderr);
                if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("shift_imm ({s}): {s}\n", .{ drv_opt, run.stdout[0..@min(run.stdout.len, 4000)] });
                try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
                try std.testing.expect(std.mem.indexOf(u8, run.stdout, "4160 checks, 0 failures") != null);
            }
            if (lvl != .o0 and lvl != .o2) continue;
            // Out-of-range constant amounts (== width, -1 as unsigned, width + 5) trap at run time.
            for (0..12) |k| {
                var kb: [4]u8 = undefined;
                const ks = try std.fmt.bufPrint(&kb, "{d}", .{k});
                const tr = try std.process.run(alloc, io, .{ .argv = &.{ "./m_bin", "trap", ks }, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(tr.stdout);
                defer alloc.free(tr.stderr);
                if (tr.term != .signal) {
                    std.debug.print("trap case {d} did not trap: {s}\n", .{ k, tr.stdout });
                    return error.TestUnexpectedResult;
                }
            }
        }
    }
}

test "M05P/P6.R1 x86-64 constant shifts: immediate forms without a range check or rcx at O0-Oz; out-of-range constants still trap" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const pipeline = @import("../opt/pipeline.zig");
    // Arena: 24 pipeline runs over 165 functions; leaks are covered by the other pipeline tests.
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;
    // Shifts (with the 12 out-of-range functions), then rotates; products by 2^k stay `imul`
    // (as `shl` they measured no faster: ROADMAP P6.R1).
    const Fx = struct { path: []const u8, checked: usize, immediate: usize, at_least: usize };
    const fixtures = [_]Fx{
        .{ .path = "tests/fixtures/shift_imm.hir", .checked = 12, .immediate = 57, .at_least = 40 },
        .{ .path = "tests/fixtures/rot_mul_imm.hir", .checked = 0, .immediate = 20, .at_least = 20 },
    };
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    // Selected MIR (no byte scan: x86 immediates may contain any pattern). Behaviour is covered by
    // the xcheck runs of the same fixture on Linux and Windows.
    for (fixtures) |fx| for ([_]target_mod.Target{ .x86_64_linux, .x86_64_windows }) |t| {
        const src = try std.Io.Dir.cwd().readFileAlloc(io, fx.path, alloc, .limited(1 << 20));
        for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try @import("../hir/verifier.zig").verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            var checked: usize = 0;
            var immediate: usize = 0;
            for (m.functions.items) |*f| {
                const name = m.symbols.resolve(f.name).?;
                const oob = std.mem.startsWith(u8, name, "oob_");
                const narrow_rot = std.mem.startsWith(u8, name, "rotl_i8") or std.mem.startsWith(u8, name, "rotr_i8") or
                    std.mem.startsWith(u8, name, "rotl_i16") or std.mem.startsWith(u8, name, "rotr_i16");
                var mf = try x64_isel.selectFunction(alloc, t, feats.x86_64, &m, f, false);
                defer mf.deinit();
                for (mf.insts.items) |inst| {
                    if (inst.op != .target_op) continue;
                    const ops = inst.operands.slice(@import("../mir/mir.zig").MOperand, mf.operand_pool.items);
                    switch (@as(x64_isel.X86Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
                        .shift => {
                            try std.testing.expect(oob or narrow_rot);
                            if (oob) {
                                try std.testing.expect(inst.has_side_effects);
                                checked += 1;
                            }
                        },
                        .shift_imm => {
                            try std.testing.expect(!oob);
                            try std.testing.expectEqual(@as(u32, 0), inst.clobber_gpr_mask);
                            try std.testing.expectEqual(@as(?u8, 1), inst.tie_src); // `shl r, n` works in place
                            const amount = ops[4].kind.imm_u64;
                            try std.testing.expect(amount > 0 and amount < ops[3].kind.imm_u64);
                            immediate += 1;
                            // `<op>_i<width>_<k>`: the k-th amount of the fixture, as a literal.
                            var it = std.mem.splitScalar(u8, name, '_');
                            const op = it.next().?;
                            const w = std.fmt.parseInt(u64, (it.next() orelse continue)[1..], 10) catch continue;
                            const kind: x64_isel.ShiftKind = @fromBackingInt(@intCast(@as(u8, @intCast(ops[2].kind.imm_u64))));
                            const k = std.fmt.parseInt(usize, it.next() orelse continue, 10) catch continue;
                            if (std.mem.eql(u8, op, "rotl") or std.mem.eql(u8, op, "rotr")) {
                                const want = [_]u64{ 0, 1, w / 2 - 3, w - 1, 0, 5, w - 1 };
                                try std.testing.expectEqual(if (op[3] == 'l') x64_isel.ShiftKind.rotl else .rotr, kind);
                                try std.testing.expectEqual(want[k], amount);
                            } else {
                                // The amount is spelled in the name: 0, 1, 3, width - 1.
                                try std.testing.expectEqual(@as(u64, k), amount);
                            }
                        },
                        else => {},
                    }
                }
            }
            try std.testing.expectEqual(fx.checked, checked);
            // In range and nonzero: 48 shifts + 9 in the combined functions; 20 rotates.
            if (lvl == .o0) try std.testing.expectEqual(fx.immediate, immediate);
            try std.testing.expect(immediate >= fx.at_least);
        }
    };
}

test "P6.R9/P6.T2 vector integer operations without a lowering are rejected by selection and compile once expanded" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    // Unsupported vector forms must fail with a structured error, never inside the encoder.
    const forms = [_][]const u8{ "%z = add.trap.s %x, %y", "%z, %o = add.checked.u %x, %y", "%z = mul.saturating.s %x, %y", "%z = srem %x, %y", "%z = udiv %x, %y", "%z = rotl %x, %y", "%z = popcnt %x" };
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        for (forms) |f| for ([_][]const u8{ "16, i8", "8, i16", "4, i32", "2, i64" }) |ty| {
            const src = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t requires [simd]\nfunc @f(%a: ptr, %b: ptr) -> void [cc(c), export] {{\nentry:\n    %x = load.vec<{s}> %a [align(1)]\n    %y = load.vec<{s}> %b [align(1)]\n    {s}\n    store %b, %z [align(1)]\n    ret\n}}\n", .{ ty, ty, f });
            defer alloc.free(src);
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            try std.testing.expectError(error.UnsupportedInstruction, compileModuleToObjectWithOptions(alloc, t, feats, &m, .{}));
            try std.testing.expect(try expand.run(alloc, &m, t, feats));
            try verifier.verify(&m, &diags, .{});
            alloc.free(try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{}));
        };
    }
}

test "P6.T1 every opcode is executed by a native fixture or only through its expansion, on each architecture" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const opcodes = @import("../hir/opcodes.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const Op = opcodes.Opcode;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    // Opcodes used by the fixtures `tools/xcheck.zig` links with a C driver and runs, per architecture.
    var covered: [2]std.EnumSet(Op) = @splat(.empty); // aarch64, x86_64
    const runner = try std.Io.Dir.cwd().readFileAlloc(io, "tools/xcheck.zig", alloc, .limited(1 << 20));
    defer alloc.free(runner);
    var dir = try std.Io.Dir.cwd().openDir(io, "tests/fixtures", .{ .iterate = true });
    defer dir.close(io);
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        const name = std.mem.cutSuffix(u8, entry.name, "_driver.c") orelse continue;
        const key = try std.fmt.allocPrint(alloc, ".{{ .name = \"{s}\",", .{name});
        defer alloc.free(key);
        const at = std.mem.indexOf(u8, runner, key) orelse {
            std.debug.print("tests/fixtures/{s} is not in the fixture list of tools/xcheck.zig\n", .{entry.name});
            return error.FixtureNotExecuted;
        };
        const line = runner[at..std.mem.indexOfScalarPos(u8, runner, at, '\n').?];
        const hir_name = try std.fmt.allocPrint(alloc, "{s}.hir", .{name});
        defer alloc.free(hir_name);
        const src = try dir.readFileAlloc(io, hir_name, alloc, .limited(1 << 20));
        defer alloc.free(src);
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        for (m.functions.items) |f| for (f.insts.items) |inst| {
            const op = opcodes.fromId(inst.opcode).?;
            if (std.mem.indexOf(u8, line, ".arch = .x86_64") == null) covered[0].insert(op);
            if (std.mem.indexOf(u8, line, ".arch = .aarch64") == null) covered[1].insert(op);
        };
    }

    // Not selected on the listed architectures: `opt.expand` rewrites them (executed by
    // `zig build xcheck-matrix`); without it selection must fail with a structured error.
    const Rejected = struct { op: Op, body: []const u8, a64: bool };
    const masked = "    %x = load.vec<4, i32> %a\n    %y = load.vec<4, i32> %b\n    %i = load.vec<4, isize> %b\n    %m = icmp.slt %x, %y\n";
    const rejected = [_]Rejected{
        .{ .op = .vload_masked, .a64 = true, .body = masked ++ "    %r = vload.masked.vec<4, i32> %a, %m, %x\n    store %b, %r\n" },
        .{ .op = .vstore_masked, .a64 = true, .body = masked ++ "    vstore.masked %a, %x, %m\n" },
        .{ .op = .gather, .a64 = true, .body = masked ++ "    %r = gather.vec<4, i32> %a, %i, %m, %x\n    store %b, %r\n" },
        .{ .op = .scatter, .a64 = true, .body = masked ++ "    scatter %a, %i, %x, %m\n" },
        .{ .op = .fpconvert, .a64 = false, .body = "    %h = load.f16 %a\n    %r = fpconvert.bf16 %h\n    store %b, %r\n" },
        .{ .op = .addrspacecast, .a64 = false, .body = "    %r = addrspacecast.ptr %a\n    store %b, %r\n" },
    };
    var missing: usize = 0;
    for (std.enums.values(Op)) |op| for (covered, [_][]const u8{ "aarch64", "x86_64" }, 0..) |set, arch, k| {
        const no_lowering = for (rejected) |r| {
            if (r.op == op and (k == 1 or r.a64)) break true;
        } else false;
        if (set.contains(op) != no_lowering) continue;
        missing += 1;
        std.debug.print("{s} on {s}: {s}\n", .{ opcodes.info(op).mnemonic, arch, if (no_lowering) "executed by a fixture, so drop it from `rejected`" else "no fixture executes it (see tests/fixtures/op_*.hir)" });
    };
    try std.testing.expectEqual(0, missing);

    for (rejected) |r| for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        if (!r.a64 and t.arch == .aarch64) continue;
        const src = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t requires [simd]\nfunc @f(%a: ptr, %b: ptr) -> void [cc(c), export] {{\nentry:\n{s}    ret\n}}\n", .{r.body});
        defer alloc.free(src);
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(t);
        try std.testing.expectError(error.UnsupportedInstruction, compileModuleToObjectWithOptions(alloc, t, feats, &m, .{}));
        try std.testing.expect(try expand.run(alloc, &m, t, feats));
        try verifier.verify(&m, &diags, .{});
        alloc.free(try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{}));
    };
}

test "P6.T1 opcode fixtures match their C oracles natively" {
    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return error.SkipZigTest;
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const Cmd = struct {
        fn ok(dir: std.Io.Dir, argv: []const []const u8) !void {
            const r = try std.process.run(alloc, io, .{ .argv = argv, .cwd = .{ .dir = dir } });
            defer alloc.free(r.stdout);
            defer alloc.free(r.stderr);
            if (r.term == .exited and r.term.exited == 0) return;
            std.debug.print("{s}\n{s}{s}", .{ argv[argv.len - 1], r.stdout, r.stderr });
            return error.CommandFailed;
        }
    };
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    const t: target_mod.Target = .aarch64_macos;
    const feats = features_mod.TargetFeatures.baselineFor(t);
    inline for (.{ "op_scalar", "op_round", "op_vec", "op_a64" }) |fixture| {
        const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/" ++ fixture ++ ".hir", alloc, .limited(1 << 20));
        defer alloc.free(src);
        const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/" ++ fixture ++ "_driver.c", alloc, .limited(1 << 20));
        defer alloc.free(driver);
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
        try Cmd.ok(tmp.dir, &.{ "/usr/bin/cc", "-std=c11", "-O1", "-c", "driver.c" });
        for ([_]pipeline.OptLevel{ .o0, .o2 }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
            try Cmd.ok(tmp.dir, &.{ "/usr/bin/cc", "driver.o", "m.o", "-o", "m_bin" });
            try Cmd.ok(tmp.dir, &.{"./m_bin"});
        }
    }
}

test "P6.R9 vector saturation, permutes and constant products, copysign and atomics match their C oracles" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    for ([_][]const u8{ "vec_sat", "vec_perm", "atomics_ops", "wide_sum", "mixed_fp", "nan_mode" }) |fixture| {
        const hir_path = try std.fmt.allocPrint(alloc, "tests/fixtures/{s}.hir", .{fixture});
        defer alloc.free(hir_path);
        const c_path = try std.fmt.allocPrint(alloc, "tests/fixtures/{s}_driver.c", .{fixture});
        defer alloc.free(c_path);
        const src = try std.Io.Dir.cwd().readFileAlloc(io, hir_path, alloc, .limited(1 << 20));
        defer alloc.free(src);
        const driver = try std.Io.Dir.cwd().readFileAlloc(io, c_path, alloc, .limited(1 << 20));
        defer alloc.free(driver);
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        const native = builtin.os.tag == .macos and builtin.cpu.arch == .aarch64;
        if (native) try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
        for ([_]target_mod.Target{ .aarch64_macos, .x86_64_linux, .x86_64_windows }) |t| {
            for ([_]pipeline.OptLevel{ .o0, .o2 }) |lvl| {
                var m = try parser.parse(&ctx, src, &diags);
                defer m.deinit();
                try verifier.verify(&m, &diags, .{});
                const feats = features_mod.TargetFeatures.baselineFor(t);
                _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
                const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
                defer alloc.free(obj);
                if (!native or t.os != .macos) continue;
                try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
                const cc = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/cc", "-std=c11", "-O1", "driver.c", "m.o", "-o", "m_bin" }, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(cc.stdout);
                defer alloc.free(cc.stderr);
                try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
                const run = try std.process.run(alloc, io, .{ .argv = &.{"./m_bin"}, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(run.stdout);
                defer alloc.free(run.stderr);
                try std.testing.expect(run.term == .exited and run.term.exited == 0);
            }
        }
    }
}

test "M05P/P4.4 vector shifts: loop-vectorized NEON SHL/USHR/SSHR #imm except at O0 and Oz; native results match the C oracle at O0-Oz; out-of-range loops still trap" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/vec_shift.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/vec_shift_driver.c", alloc, .limited(1 << 20));
    defer alloc.free(driver);
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const native = builtin.os.tag == .macos and builtin.cpu.arch == .aarch64;
    if (native) try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux }) |t| {
        for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            // 128-bit SHL/USHR/SSHR (immediate) words: Q=1, immh != 0 (byte scan, host-independent).
            var vsh: usize = 0;
            var i: usize = 0;
            while (i + 4 <= obj.len) : (i += 4) {
                const w = std.mem.readInt(u32, obj[i..][0..4], .little);
                const immh = (w >> 19) & 0xf;
                const form = w & 0xff80_fc00;
                if (immh != 0 and (form == 0x4f00_5400 or form == 0x6f00_0400 or form == 0x4f00_0400)) vsh += 1;
            }
            // 15 hand-written vector shifts at every level; only the loop vectorizer adds more (SLP
            // does not group shifts), at least one per vectorized kernel (56).
            if (lvl == .o1 or lvl == .o2 or lvl == .o3) try std.testing.expect(vsh >= 15 + 56) else try std.testing.expectEqual(@as(usize, if (lvl == .os) 62 else 15), vsh);
            if (!native or t.os != .macos) continue;

            try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
            const cc = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/cc", "-std=c11", "-O1", "driver.c", "m.o", "-o", "m_bin" }, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(cc.stdout);
            defer alloc.free(cc.stderr);
            try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
            const run = try std.process.run(alloc, io, .{ .argv = &.{"./m_bin"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run.stdout);
            defer alloc.free(run.stderr);
            if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("{s}\n", .{run.stdout[0..@min(run.stdout.len, 4000)]});
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
            try std.testing.expect(std.mem.indexOf(u8, run.stdout, "1382400 checks, 0 failures") != null);
            if (lvl != .o2 and lvl != .o3) continue;
            for (0..3) |k| {
                var kb: [4]u8 = undefined;
                const ks = try std.fmt.bufPrint(&kb, "{d}", .{k});
                const tr = try std.process.run(alloc, io, .{ .argv = &.{ "./m_bin", "trap", ks }, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(tr.stdout);
                defer alloc.free(tr.stderr);
                if (tr.term != .signal) {
                    std.debug.print("trap case {d} did not trap: {s}\n", .{ k, tr.stdout });
                    return error.TestUnexpectedResult;
                }
            }
        }
    }

    // A vector shift whose amount is not a splat constant would need per-lane range checks: both
    // backends reject it with an error instead of emitting an unchecked shift.
    const var_src =
        \\hir 0.1
        \\module @m
        \\func @f(%p: ptr, %k: i32) -> void [cc(c), export] {
        \\entry:
        \\    %v = load.vec<4, i32> %p [align(4)]
        \\    %s = splat.vec<4, i32> %k
        \\    %r = shl %v, %s
        \\    store %p, %r [align(4)]
        \\    ret
        \\}
    ;
    for ([_]target_mod.Target{ .aarch64_macos, .x86_64_linux }) |t| {
        var m = try parser.parse(&ctx, var_src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(t);
        if (compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = 0 })) |obj| {
            alloc.free(obj);
            return error.TestUnexpectedResult;
        } else |_| {}
    }
}

test "M05P/P4.4 if-conversion: hammock loop bodies become NEON BSL selects except at O0 and Oz; native results match the C oracle at O0-Oz" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/if_conv.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/if_conv_driver.c", alloc, .limited(1 << 20));
    defer alloc.free(driver);
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const native = builtin.os.tag == .macos and builtin.cpu.arch == .aarch64;
    if (native) try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux }) |t| {
        for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = features_mod.TargetFeatures.baselineFor(t);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            // 128-bit BSL/BIT/BIF words (byte scan, host-independent): the fixture has no vector
            // selects of its own, so they come only from if-converted, vectorized loops.
            var bsl: usize = 0;
            var i: usize = 0;
            while (i + 4 <= obj.len) : (i += 4) {
                const w = std.mem.readInt(u32, obj[i..][0..4], .little);
                const form = w & 0xffe0_fc00;
                if (form == 0x6e60_1c00 or form == 0x6ea0_1c00 or form == 0x6ee0_1c00) bsl += 1;
            }
            // Os vectorizes the three loops that only read (P5.3).
            if (lvl != .o0 and lvl != .oz) try std.testing.expect(bsl >= 20) else try std.testing.expectEqual(@as(usize, 0), bsl);
            if (!native or t.os != .macos) continue;

            try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
            const cc = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/cc", "-std=c11", "-O1", "-ffp-contract=off", "driver.c", "m.o", "-o", "m_bin" }, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(cc.stdout);
            defer alloc.free(cc.stderr);
            try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
            const run = try std.process.run(alloc, io, .{ .argv = &.{"./m_bin"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run.stdout);
            defer alloc.free(run.stderr);
            if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("{s}\n", .{run.stdout[0..@min(run.stdout.len, 4000)]});
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
            try std.testing.expect(std.mem.indexOf(u8, run.stdout, "531080 checks, 0 failures") != null);
        }
    }
}

test "M05P/P4.3 no FP contraction on any CPU model: fmul+fadd/fsub stay separate (IR, object, native result); explicit fma fuses" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const printer = @import("../hir/printer.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    // Inputs make fused and unfused results differ: (1+2^-27)^2 - (1+2^-26) is 0 unfused, 2^-54 fused.
    const src =
        \\hir 0.1
        \\module @nofma
        \\func @mac64(%a: f64, %b: f64, %c: f64) -> f64 [cc(c), export] {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %r = fadd %m, %c
        \\    ret %r
        \\}
        \\func @msub32(%a: f32, %b: f32, %c: f32) -> f32 [cc(c), export] {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %r = fsub %c, %m
        \\    ret %r
        \\}
        \\func @saxpy(%x: ptr, %y: ptr, %n: isize, %a: f32) -> i32 [cc(c), export] {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %px = ptrindex.f32 %x, %i
        \\    %py = ptrindex.f32 %y, %i
        \\    %xv = load.f32 %px [align(4)]
        \\    %yv = load.f32 %py [align(4)]
        \\    %m = fmul %a, %xv
        \\    %r = fadd %m, %yv
        \\    store %py, %r [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret 0
        \\}
        \\func @fma64(%a: f64, %b: f64, %c: f64) -> f64 [cc(c), export] {
        \\entry:
        \\    %r = fma %a, %b, %c
        \\    ret %r
        \\}
    ;
    const driver =
        \\#include <stdio.h>
        \\extern double mac64(double, double, double);
        \\extern float msub32(float, float, float);
        \\extern int saxpy(float *, float *, long, float);
        \\extern double fma64(double, double, double);
        \\int main(void) {
        \\    int fails = 0;
        \\    double a = 1.0 + 0x1p-27, c = -(1.0 + 0x1p-26);
        \\    if (mac64(a, a, c) != 0.0) { printf("mac64 contracted\n"); fails++; }
        \\    if (fma64(a, a, c) != 0x1p-54) { printf("fma64 not fused\n"); fails++; }
        \\    float fa = 1.0f + 0x1p-12f, fc = 1.0f + 0x1p-11f;
        \\    if (msub32(fa, fa, fc) != 0.0f) { printf("msub32 contracted\n"); fails++; }
        \\    float x[67], y[67];
        \\    for (int n = 0; n <= 67; n += 67) {
        \\        for (int i = 0; i < 67; i++) { x[i] = fa; y[i] = -fc; }
        \\        saxpy(x, y, n, fa);
        \\        for (int i = 0; i < 67; i++) if (y[i] != (i < n ? 0.0f : -fc)) { printf("saxpy[%d] n=%d\n", i, n); fails++; }
        \\    }
        \\    printf("nofma: %d failures\n", fails);
        \\    return fails != 0;
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    const fused = [_][]const u8{ "fmadd", "fmsub", "fnmadd", "fnmsub", "fmla", "fmls" };
    const Cfg = struct { t: target_mod.Target, cpu: ?[]const u8 };
    const cfgs = [_]Cfg{
        .{ .t = .aarch64_macos, .cpu = null },       .{ .t = .aarch64_linux, .cpu = "apple-m4" },
        .{ .t = .aarch64_linux, .cpu = null },       .{ .t = .x86_64_linux, .cpu = "znver4" },
        .{ .t = .x86_64_linux, .cpu = "x86-64-v3" }, .{ .t = .x86_64_windows, .cpu = "znver4" },
    };
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const can_disasm = builtin.os.tag == .macos;
    for (cfgs) |cfg| {
        const feats = try features_mod.parseCpuAndFeatures(cfg.t, cfg.cpu, null);
        for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            _ = try pipeline.runWithFeatures(alloc, &m, cfg.t, feats, lvl, null);
            // The optimizer introduces no `fma`: only @fma64's explicit one survives.
            var aw: std.Io.Writer.Allocating = .init(alloc);
            defer aw.deinit();
            try printer.printModule(&m, &aw.writer);
            try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, aw.written(), " fma "));
            const obj = try compileModuleToObjectWithOptions(alloc, cfg.t, feats, &m, .{ .opt_level = @backingInt(lvl) });
            defer alloc.free(obj);
            if (!can_disasm) continue;
            try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
            const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "m.o" }, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(od.stdout);
            defer alloc.free(od.stderr);
            try std.testing.expect(od.term == .exited and od.term.exited == 0);
            // Every fused instruction lies in @fma64, and it has one. Behind it there is at most the copy
            // of @saxpy for long loops (P6.V3).
            const at = std.mem.indexOf(u8, od.stdout, "fma64>:") orelse return error.TestUnexpectedResult;
            const copies = @intFromBool(cfg.t.arch == .aarch64 and lvl == .o3);
            try std.testing.expectEqual(@as(usize, 1) + copies, std.mem.count(u8, od.stdout[at..], ">:"));
            const end = std.mem.indexOfPos(u8, od.stdout, at, "__hadron_long_saxpy>:") orelse od.stdout.len;
            try std.testing.expectEqual(copies == 1, end < od.stdout.len);
            for (fused) |needle| {
                if (std.mem.indexOf(u8, od.stdout[0..at], needle) != null or std.mem.indexOf(u8, od.stdout[end..], needle) != null) {
                    std.debug.print("{s} {?s} {s}: contracted {s}\n", .{ @tagName(cfg.t.arch), cfg.cpu, @tagName(lvl), needle });
                    return error.TestUnexpectedResult;
                }
            }
            var has_fused = false;
            for (fused) |needle| {
                if (std.mem.indexOf(u8, od.stdout[at..end], needle) != null) has_fused = true;
            }
            try std.testing.expect(has_fused);

            if (cfg.t.arch != .aarch64 or cfg.t.os != .macos or builtin.cpu.arch != .aarch64) continue;
            try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
            for ([_][]const u8{ "-O0", "-O2" }) |drv_opt| {
                const cc = try std.process.run(alloc, io, .{
                    .argv = &.{ "/usr/bin/cc", "-std=c11", drv_opt, "-ffp-contract=off", "driver.c", "m.o", "-o", "m_bin" },
                    .cwd = .{ .dir = tmp.dir },
                });
                defer alloc.free(cc.stdout);
                defer alloc.free(cc.stderr);
                try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
                const run = try std.process.run(alloc, io, .{ .argv = &.{"./m_bin"}, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(run.stdout);
                defer alloc.free(run.stderr);
                if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("nofma ({s}): {s}\n", .{ drv_opt, run.stdout });
                try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
                try std.testing.expect(std.mem.indexOf(u8, run.stdout, "nofma: 0 failures") != null);
            }
        }
    }
}

test "M05P/P4.2 min/max reductions: native Apple Silicon oracle at O0-O3 and Os, vector folds in the object; x86-64 vector reductions stay on the MIR backend" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/minmax_red.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const driver = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/minmax_red_driver.c", alloc, .limited(1 << 20));
    defer alloc.free(driver);

    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();

    // x86-64 (SSE2 baseline and x86-64-v3): every function compiles through the MIR backend.
    for ([_]?[]const u8{ null, "x86-64-v3" }) |cpu| {
        for ([_]pipeline.OptLevel{ .o2, .o3 }) |lvl| {
            const t = target_mod.Target.x86_64_linux;
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            const feats = try features_mod.parseCpuAndFeatures(t, cpu, null);
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            var stats: X86MirStats = .{};
            const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(lvl), .x86_stats = &stats });
            defer alloc.free(obj);
            try std.testing.expectEqual(@as(u32, 0), stats.stack_functions);
            try std.testing.expect(stats.mir_functions > 0);
        }
    }

    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const mac = target_mod.Target.aarch64_macos;
    try tmp.dir.writeFile(io, .{ .sub_path = "driver.c", .data = driver });
    for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os }) |lvl| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(mac);
        _ = try pipeline.runWithFeatures(alloc, &m, mac, feats, lvl, null);
        const obj = try compileModuleToObjectWithOptions(alloc, mac, feats, &m, .{ .opt_level = @backingInt(lvl) });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "m.o", .data = obj });
        for ([_][]const u8{ "-O0", "-O2" }) |drv_opt| {
            const cc = try std.process.run(alloc, io, .{
                .argv = &.{ "/usr/bin/cc", "-std=c11", drv_opt, "-ffp-contract=off", "driver.c", "m.o", "-o", "m_bin" },
                .cwd = .{ .dir = tmp.dir },
            });
            defer alloc.free(cc.stdout);
            defer alloc.free(cc.stderr);
            if (!(cc.term == .exited and cc.term.exited == 0)) std.debug.print("cc {s} stderr: {s}\n", .{ drv_opt, cc.stderr });
            try std.testing.expect(cc.term == .exited and cc.term.exited == 0);
            const run = try std.process.run(alloc, io, .{ .argv = &.{"./m_bin"}, .cwd = .{ .dir = tmp.dir } });
            defer alloc.free(run.stdout);
            defer alloc.free(run.stderr);
            if (!(run.term == .exited and run.term.exited == 0)) std.debug.print("minmax_red ({s}): {s}\n", .{ drv_opt, run.stdout[0..@min(run.stdout.len, 4000)] });
            try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run.term);
            try std.testing.expect(std.mem.indexOf(u8, run.stdout, ", 0 failures") != null);
        }
        if (lvl != .o2) continue;
        // Integer min/max fuse to SMIN/SMAX/UMIN/UMAX (8/16/32-bit lanes); 64-bit lanes keep the
        // compare + select; FP min/max use FMIN/FMAX.
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "m.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        for ([_][]const u8{ "smin.4s", "smax.4s", "umin.16b", "umax.8h", "smin.8h", "cmgt.2d", "cmhi.2d", "fmin.4s", "fmax.2d" }) |needle| {
            if (std.mem.indexOf(u8, od.stdout, needle) == null) {
                std.debug.print("missing AArch64 form: {s}\n", .{needle});
                return error.TestUnexpectedResult;
            }
        }
        // Copy-free .vbsl (M05P/A64Q2) emits bsl.16b, bit.16b, or bif.16b depending on dst aliasing.
        if (std.mem.indexOf(u8, od.stdout, "bsl.16b") == null and
            std.mem.indexOf(u8, od.stdout, "bit.16b") == null and
            std.mem.indexOf(u8, od.stdout, "bif.16b") == null)
        {
            std.debug.print("missing AArch64 vector select form (bsl/bit/bif.16b)\n", .{});
            return error.TestUnexpectedResult;
        }
    }
}

test "M05P/P3.6 x86-64 bitrev is straight-line: mask-and-shift swaps plus bswap, no per-bit loop" {
    if (builtin.os.tag != .macos) return;
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const src =
        \\hir 0.1
        \\module @rev
        \\func @r8(%a: i8 [zeroext]) -> i8 [zeroext] [cc(c), export] {
        \\entry:
        \\    %v = bitrev %a
        \\    ret %v
        \\}
        \\func @r16(%a: i16 [zeroext]) -> i16 [zeroext] [cc(c), export] {
        \\entry:
        \\    %v = bitrev %a
        \\    ret %v
        \\}
        \\func @r32(%a: i32) -> i32 [cc(c), export] {
        \\entry:
        \\    %v = bitrev %a
        \\    ret %v
        \\}
        \\func @r64(%a: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %v = bitrev %a
        \\    ret %v
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    for ([_]u8{ 0, 2 }) |lvl| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const t = target_mod.Target.x86_64_linux;
        const obj = try compileModuleToObjectWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &m, .{ .opt_level = lvl });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "r.o", .data = obj });
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "-M", "intel", "r.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        // Per function: [bswap count, shl count]; any jump fails.
        var counts = [_][2]u32{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } };
        var cur: ?usize = null;
        var lines = std.mem.splitScalar(u8, od.stdout, '\n');
        while (lines.next()) |line| {
            if (std.mem.endsWith(u8, line, ">:")) {
                cur = null;
                for ([_][]const u8{ "<r8>:", "<r16>:", "<r32>:", "<r64>:" }, 0..) |n, i| {
                    if (std.mem.endsWith(u8, line, n)) cur = i;
                }
                continue;
            }
            const i = cur orelse continue;
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            const insn = std.mem.trim(u8, line[colon + 1 ..], " \t");
            try std.testing.expect(insn.len == 0 or insn[0] != 'j');
            if (std.mem.startsWith(u8, insn, "bswap")) counts[i][0] += 1;
            if (std.mem.startsWith(u8, insn, "shl") or std.mem.startsWith(u8, insn, "lea")) counts[i][1] += 1;
        }
        // Three swap steps each (in 64 bits two of them shift and add in one `lea`); bswap except for i8 (its low byte is already reversed).
        try std.testing.expectEqual([2]u32{ 0, 3 }, counts[0]);
        for (counts[1..]) |c| try std.testing.expectEqual([2]u32{ 1, 3 }, c);
    }
}

test "M05P/P3.7 code alignment: x86-64 functions and loop back-edge targets on 64 bytes at O0-O3, none at Os/Oz, AArch64 unpadded" {
    if (builtin.os.tag != .macos) return;
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    const src = try std.Io.Dir.cwd().readFileAlloc(io, "benchmarks/runtime_suite.hir", alloc, .limited(1 << 22));
    defer alloc.free(src);
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const Case = struct { t: target_mod.Target, lvl: pipeline.OptLevel, aligned: bool };
    const cases = [_]Case{
        .{ .t = .x86_64_linux, .lvl = .o0, .aligned = true },
        .{ .t = .x86_64_linux, .lvl = .o2, .aligned = true },
        .{ .t = .x86_64_windows, .lvl = .o3, .aligned = true },
        .{ .t = .x86_64_linux, .lvl = .os, .aligned = false },
        .{ .t = .x86_64_linux, .lvl = .oz, .aligned = false },
        .{ .t = .aarch64_linux, .lvl = .o2, .aligned = false },
    };
    for (cases) |c| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(c.t);
        _ = try pipeline.runWithFeatures(alloc, &m, c.t, feats, c.lvl, null);
        const obj = try compileModuleToObjectWithOptions(alloc, c.t, feats, &m, .{ .opt_level = @backingInt(c.lvl) });
        defer alloc.free(obj);
        try tmp.dir.writeFile(io, .{ .sub_path = "a.o", .data = obj });
        const od = try std.process.run(alloc, io, .{ .argv = &.{ "/usr/bin/objdump", "-d", "--no-show-raw-insn", "a.o" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(od.stdout);
        defer alloc.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);

        var funcs: u32 = 0;
        var back_edges: u32 = 0;
        var nops: u32 = 0;
        // Fall-through address of every forward jp/jne -> its target: an out-of-line NaN fix-up
        // (P6.R2) starts at the target and jumps back to the fall-through, which is no loop.
        var cold: std.AutoHashMapUnmanaged(u64, u64) = .empty;
        defer cold.deinit(alloc);
        var cond_target: ?u64 = null;
        // The same for `fmin`/`fmax` (P6.S3): a forward je to the rare cases, which jump back behind
        // the move and the MINSS that follow it, at most 24 bytes after its start.
        const Rare = struct { from: u64, to: u64 };
        var rare: std.ArrayList(Rare) = .empty;
        defer rare.deinit(alloc);
        var last_call: u64 = 0;
        // P6.R4: true while a block entered by jumps only (behind jmp/ret) has nothing but moves: the
        // copies of a split forward edge, whose jump back to the exit block is no loop.
        var only_moves = false;
        var lines = std.mem.splitScalar(u8, od.stdout, '\n');
        while (lines.next()) |line| {
            // "0000000000000140 <name>:" starts a function.
            if (line.len > 18 and line[16] == ' ' and line[17] == '<' and std.mem.endsWith(u8, line, ">:")) {
                const addr = try std.fmt.parseInt(u64, line[0..16], 16);
                funcs += 1;
                if (c.t.arch == .x86_64 and c.aligned) try std.testing.expectEqual(@as(u64, 0), addr % 64);
                continue;
            }
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            const here = std.fmt.parseInt(u64, std.mem.trim(u8, line[0..colon], " "), 16) catch continue;
            const insn = std.mem.trim(u8, line[colon + 1 ..], " \t");
            if (std.mem.startsWith(u8, insn, "nop")) nops += 1;
            // P5.3: at Os/Oz a function starts right behind the one before it, without zero bytes.
            if (!c.aligned) try std.testing.expect(!std.mem.startsWith(u8, insn, "addb\t%al, (%rax)"));
            if (std.mem.startsWith(u8, insn, "call")) last_call = here;
            const split_copies = only_moves;
            const ends = std.mem.startsWith(u8, insn, "jmp") or std.mem.startsWith(u8, insn, "ret") or std.mem.startsWith(u8, insn, "b\t") or std.mem.startsWith(u8, insn, "ud2");
            only_moves = ends or (only_moves and (std.mem.startsWith(u8, insn, "mov") or std.mem.startsWith(u8, insn, "nop") or std.mem.startsWith(u8, insn, "xor")));
            if (cond_target) |ct| if (ct > here) try cold.put(alloc, here, ct);
            cond_target = null;
            if (std.mem.startsWith(u8, insn, "jp\t0x") or std.mem.startsWith(u8, insn, "jne\t0x")) {
                const e = std.mem.indexOfScalar(u8, insn, ' ') orelse insn.len;
                cond_target = try std.fmt.parseInt(u64, insn[std.mem.indexOfScalar(u8, insn, '\t').? + 3 .. e], 16);
            }
            if (std.mem.startsWith(u8, insn, "je\t0x")) {
                const e = std.mem.indexOfScalar(u8, insn, ' ') orelse insn.len;
                const to = try std.fmt.parseInt(u64, insn[5..e], 16);
                if (to > here) try rare.append(alloc, .{ .from = here, .to = to });
            }
            // Back edges. Rotated loops (P6.R4, x86-64 at O2/O3) end in the loop test, nearly always
            // `jl`; the other levels jump back unconditionally ("jmp 0x... <f+0x..>" / "b 0x...").
            // Emitter-internal loops (bit reversal, cmpxchg retry, stack probes) use `jne`. At O2/O3 a
            // backward `jmp` may also leave a vector loop for its scalar rest, which is no loop.
            const rotated = c.t.arch == .x86_64 and (c.lvl == .o2 or c.lvl == .o3);
            // Counted loops at Os and Oz end in their test as well.
            const tested = c.lvl == .os or c.lvl == .oz;
            const is_jmp = if (rotated or (tested and std.mem.startsWith(u8, insn, "jl\t0x"))) std.mem.startsWith(u8, insn, "jl\t0x") else std.mem.startsWith(u8, insn, "jmp\t0x") or std.mem.startsWith(u8, insn, "b\t0x");
            if (!is_jmp) continue;
            const sp = std.mem.indexOfScalar(u8, insn, '\t').?;
            const end = std.mem.indexOfScalarPos(u8, insn, sp, ' ') orelse insn.len;
            const target = try std.fmt.parseInt(u64, insn[sp + 3 .. end], 16);
            if (target >= here or split_copies) continue;
            if (cold.get(target)) |start| if (start < here and here - start < 80) continue;
            const from_rare = for (rare.items) |q| {
                if (q.to < here and here - q.to < 80 and target > q.from and target - q.from <= 24) break true;
            } else false;
            if (from_rare) continue;
            if (c.aligned and last_call >= target) continue; // P6.R3: loops with calls are not padded
            back_edges += 1;
            if (c.aligned) try std.testing.expectEqual(@as(u64, 0), target % 64);
        }
        try std.testing.expect(funcs > 30);
        try std.testing.expect(back_edges > 20);
        if (c.aligned) try std.testing.expect(nops > 0) else try std.testing.expectEqual(@as(u32, 0), nops);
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
    // imul rdi, rsi; lea rax, [rdi + rdx]; ret
    // (clang/objdump-verified; P2.3 ties the product to its first source, so `imul` needs no copy;
    // no stack slot is touched, unlike the stack-slot backend, so P6.R8 sets up no frame).
    try std.testing.expectEqualSlices(u8, &.{
        0x48, 0x0f, 0xaf, 0xfe, 0x48, 0x8d, 0x04, 0x17, 0xc3,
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

test "P5.1 regression: AArch64 branchless full-width saturating add/sub matches the interpreter natively (boundaries, aliased operands, literal operands)" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;

    const ops = [_][]const u8{ "add.saturating.s", "add.saturating.u", "sub.saturating.s", "sub.saturating.u" };
    const tys = [_][]const u8{ "i32", "i64" };
    var src_w: std.Io.Writer.Allocating = .init(alloc);
    defer src_w.deinit();
    const w = &src_w.writer;
    try w.writeAll("hir 0.1\nmodule @sat\n");
    for (tys) |ty| {
        for (ops, 0..) |op, k| {
            // Two registers, the same register twice, a literal on either side.
            try w.print("func @f{s}_{d}(%a: {s}, %b: {s}) -> {s} [cc(c), export] {{\nentry:\n    %r = {s} %a, %b\n    ret %r\n}}\n", .{ ty, k, ty, ty, ty, op });
            try w.print("func @g{s}_{d}(%a: {s}) -> {s} [cc(c), export] {{\nentry:\n    %r = {s} %a, %a\n    ret %r\n}}\n", .{ ty, k, ty, ty, op });
            try w.print("func @h{s}_{d}(%a: {s}) -> {s} [cc(c), export] {{\nentry:\n    %r = {s} %a, 3\n    ret %r\n}}\n", .{ ty, k, ty, ty, op });
            try w.print("func @l{s}_{d}(%a: {s}) -> {s} [cc(c), export] {{\nentry:\n    %r = {s} -5, %a\n    ret %r\n}}\n", .{ ty, k, ty, ty, op });
        }
    }
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src_w.written(), &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const mac = target_mod.Target.aarch64_macos;
    const v64 = [_]i64{ std.math.minInt(i64), std.math.minInt(i64) + 1, std.math.minInt(i64) + 3, -5, -2, -1, 0, 1, 2, 3, 5, std.math.maxInt(i64) - 3, std.math.maxInt(i64) - 1, std.math.maxInt(i64), 0x7fffffff, -0x80000000, 0x100000000, 0x5DEECE66D, -0x3C6EF372FE94F82B };
    const v32 = [_]i32{ std.math.minInt(i32), std.math.minInt(i32) + 1, std.math.minInt(i32) + 3, -5, -2, -1, 0, 1, 2, 3, 5, std.math.maxInt(i32) - 3, std.math.maxInt(i32) - 1, std.math.maxInt(i32), 0x10000, -0x10001, 0x5DEECE6, -0x3C6EF372 };

    var drv: std.Io.Writer.Allocating = .init(alloc);
    defer drv.deinit();
    const d = &drv.writer;
    try d.writeAll("#include <stdint.h>\n#include <stdio.h>\n");
    for (tys) |ty| {
        const cty = if (std.mem.eql(u8, ty, "i32")) "int32_t" else "int64_t";
        for (0..ops.len) |k| {
            try d.print("extern {s} f{s}_{d}({s}, {s});\nextern {s} g{s}_{d}({s});\nextern {s} h{s}_{d}({s});\nextern {s} l{s}_{d}({s});\n", .{ cty, ty, k, cty, cty, cty, ty, k, cty, cty, ty, k, cty, cty, ty, k, cty });
        }
    }
    try d.writeAll("int main(void) {\n    int bad = 0;\n");
    var n_checks: usize = 0;
    for (tys) |ty| {
        const is32 = std.mem.eql(u8, ty, "i32");
        const cty = if (is32) "int32_t" else "int64_t";
        const n_vals = if (is32) v32.len else v64.len;
        for (0..ops.len) |k| {
            for (0..n_vals) |ia| {
                const a: interp.RuntimeValue = if (is32) .{ .i32_val = @bitCast(v32[ia]) } else .{ .i64_val = @bitCast(v64[ia]) };
                const a_txt: i64 = if (is32) v32[ia] else v64[ia];
                for ([_]u8{ 'g', 'h', 'l' }) |kind| {
                    var name_buf: [16]u8 = undefined;
                    const name = try std.fmt.bufPrint(&name_buf, "{c}{s}_{d}", .{ kind, ty, k });
                    var r = try interp.runFunction(alloc, &mod, name, &.{a}, .{ .target = mac });
                    defer r.deinit();
                    const want: i64 = if (is32) @as(i32, @bitCast(r.status.returned[0].i32_val)) else @bitCast(r.status.returned[0].i64_val);
                    try d.print("    if ({s}(({s})({d}LL)) != ({s})({d}LL)) {{ printf(\"{s} {d}\\n\"); bad = 1; }}\n", .{ name, cty, a_txt, cty, want, name, a_txt });
                    n_checks += 1;
                }
                for (0..n_vals) |ib| {
                    const b: interp.RuntimeValue = if (is32) .{ .i32_val = @bitCast(v32[ib]) } else .{ .i64_val = @bitCast(v64[ib]) };
                    const b_txt: i64 = if (is32) v32[ib] else v64[ib];
                    var name_buf: [16]u8 = undefined;
                    const name = try std.fmt.bufPrint(&name_buf, "f{s}_{d}", .{ ty, k });
                    var r = try interp.runFunction(alloc, &mod, name, &.{ a, b }, .{ .target = mac });
                    defer r.deinit();
                    const want: i64 = if (is32) @as(i32, @bitCast(r.status.returned[0].i32_val)) else @bitCast(r.status.returned[0].i64_val);
                    try d.print("    if ({s}(({s})({d}LL), ({s})({d}LL)) != ({s})({d}LL)) {{ printf(\"{s} {d} {d}\\n\"); bad = 1; }}\n", .{ name, cty, a_txt, cty, b_txt, cty, want, name, a_txt, b_txt });
                    n_checks += 1;
                }
            }
        }
    }
    try d.writeAll("    return bad;\n}\n");
    try std.testing.expect(n_checks > 2000);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver.c", .data = drv.written() });
    for ([_]u8{ 0, 1, 2, 3 }) |lvl| {
        for ([_]target_mod.Target{ target_mod.Target.aarch64_linux, mac }) |t| {
            const obj = try compileModuleToObjectWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{ .opt_level = lvl });
            defer alloc.free(obj);
            if (!(builtin.os.tag == .macos and builtin.cpu.arch == .aarch64) or t.os != .macos) continue;
            try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "sat.o", .data = obj });
            for ([_][]const u8{ "-O0", "-O2" }) |copt| {
                const cc_res = try std.process.run(alloc, std.testing.io, .{ .argv = &.{ "/usr/bin/cc", copt, "driver.c", "sat.o", "-o", "sat" }, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(cc_res.stdout);
                defer alloc.free(cc_res.stderr);
                try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);
                const run_res = try std.process.run(alloc, std.testing.io, .{ .argv = &.{"./sat"}, .cwd = .{ .dir = tmp.dir } });
                defer alloc.free(run_res.stdout);
                defer alloc.free(run_res.stderr);
                if (!(run_res.term == .exited and run_res.term.exited == 0)) std.debug.print("O{d} {s}: {s}\n", .{ lvl, copt, run_res.stdout });
                try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, run_res.term);
            }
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

fn profiledObject(
    alloc: std.mem.Allocator,
    t: target_mod.Target,
    src: []const u8,
    lvl: @import("../opt/pipeline.zig").OptLevel,
    prof: ?*profile_mod.CompileProfile,
) ![]u8 {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    const m_parse = profile_mod.begin(prof);
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    m_parse.end(.parse);
    const m_ver = profile_mod.begin(prof);
    try verifier.verify(&mod, &diags, .{});
    m_ver.end(.verify);
    const feats = features_mod.TargetFeatures.baselineFor(t);
    _ = try pipeline.runProfiled(alloc, &mod, t, feats, lvl, null, prof);
    return compileModuleToObjectWithOptions(alloc, t, feats, &mod, .{ .opt_level = @backingInt(lvl), .profile = prof });
}

test "P1.1 compile profile records every phase on all four P0 targets without changing the output" {
    const alloc = std.testing.allocator;
    const targets = [_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows };
    for (targets) |t| {
        // O3 runs every optimizer stage on these kernels (scalar, e-graph, vectorize, unroll).
        var p = profile_mod.CompileProfile.init(std.testing.io);
        const with = try profiledObject(alloc, t, h07_kernels, .o3, &p);
        defer alloc.free(with);
        const without = try profiledObject(alloc, t, h07_kernels, .o3, null);
        defer alloc.free(without);
        try std.testing.expectEqualSlices(u8, without, with);

        // `opt_verify` runs only when a stage leaves the module unverified (verification inside a
        // stage is part of that stage), so it is not required here.
        const always = [_]profile_mod.Phase{ .parse, .verify, .opt_scalar, .opt_egraph, .opt_vectorize, .opt_unroll, .isel, .regalloc, .emit, .image_finalize, .object_write };
        for (always) |ph| {
            if (p.phaseCalls(ph) == 0) {
                std.debug.print("phase {s} not recorded for {s}\n", .{ @tagName(ph), t.canonical_triple });
                return error.TestUnexpectedResult;
            }
        }
        // MIR combines (AArch64 combines; dead-constant removal on every target since P3.2) run at O1+.
        try std.testing.expect(p.phaseCalls(.mir_combine) > 0);
        try std.testing.expectEqual(p.functions, p.phaseCalls(.isel));
        try std.testing.expectEqual(p.functions, p.phaseCalls(.regalloc));
        try std.testing.expect(p.mir_insts > 0 and p.code_bytes > 0);

        // Counters are deterministic for identical input and options.
        var q = profile_mod.CompileProfile.init(std.testing.io);
        const again = try profiledObject(alloc, t, h07_kernels, .o3, &q);
        defer alloc.free(again);
        try std.testing.expectEqual(p.mir_insts, q.mir_insts);
        try std.testing.expectEqual(p.code_bytes, q.code_bytes);
        try std.testing.expectEqual(p.spill_stores, q.spill_stores);
        try std.testing.expectEqual(p.spill_reloads, q.spill_reloads);
        try std.testing.expectEqualSlices(u32, &p.calls, &q.calls);
    }
    // O0 skips the optimizer entirely.
    var p0 = profile_mod.CompileProfile.init(std.testing.io);
    const o0 = try profiledObject(alloc, .x86_64_linux, h07_kernels, .o0, &p0);
    defer alloc.free(o0);
    try std.testing.expectEqual(@as(u32, 0), p0.phaseCalls(.opt_scalar));
    try std.testing.expect(p0.phaseCalls(.isel) > 0);
}

test "P1.3 regression: readonly globals holding symbol addresses are emitted outside read-only sections" {
    // Found by bench-runtime: a readonly function-pointer table was placed in `__const`/`.rodata`,
    // so its absolute relocations became text relocations that PIE links reject (ld64 "illegal
    // text-relocations"). Address-free readonly globals stay read-only.
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const src =
        \\hir 0.1
        \\module @ro_reloc
        \\func @f0(%x: i64) -> i64 [cc(c)] {
        \\entry:
        \\    ret %x
        \\}
        \\global @table: array<2, fnptr<(i64)->i64, c>> [readonly] = [addr(@f0), addr(@f0)]
        \\global @plain: i64 [readonly] = 42
        \\func @use(%k: isize, %x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %t = addr @table
        \\    %pf = ptrindex.fnptr<(i64)->i64, c> %t, %k
        \\    %f = load.fnptr<(i64)->i64, c> %pf [align(8)]
        \\    %r = call.indirect %f(%x)
        \\    %pp = addr @plain
        \\    %c = load.i64 %pp [align(8)]
        \\    %s = add %r, %c
        \\    ret %s
        \\}
    ;
    const alloc = std.testing.allocator;
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var img = try compileModuleToImageWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{});
        defer img.deinit();
        var seen: u32 = 0;
        for (img.symbols.items) |sym| {
            const si = sym.section_index orelse continue;
            const kind = img.sections.items[si].kind;
            if (std.mem.eql(u8, sym.name, "table")) {
                try std.testing.expectEqual(image.SectionKind.data, kind);
                seen += 1;
            } else if (std.mem.eql(u8, sym.name, "plain")) {
                try std.testing.expectEqual(image.SectionKind.rodata, kind);
                seen += 1;
            }
        }
        try std.testing.expectEqual(@as(u32, 2), seen);
        // The table's relocations must not target a read-only section.
        for (img.fixups.items) |fx| try std.testing.expect(img.sections.items[fx.section_index].kind != .rodata);
    }
}

test "P6.0b native i128 mul/shl/lshr/ashr: AArch64 execution against clang __int128 (values and >= 128 traps); all P0 targets select at O0-Oz" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @i128t
        \\func @m(%pa: ptr, %pb: ptr, %po: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %b = load.i128 %pb [align(16)]
        \\    %r = mul %a, %b
        \\    store %po, %r [align(16)]
        \\    ret
        \\}
        \\func @sl(%pa: ptr, %pb: ptr, %po: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %b = load.i128 %pb [align(16)]
        \\    %r = shl %a, %b
        \\    store %po, %r [align(16)]
        \\    ret
        \\}
        \\func @sr(%pa: ptr, %pb: ptr, %po: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %b = load.i128 %pb [align(16)]
        \\    %r = lshr %a, %b
        \\    store %po, %r [align(16)]
        \\    ret
        \\}
        \\func @sa(%pa: ptr, %pb: ptr, %po: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %b = load.i128 %pb [align(16)]
        \\    %r = ashr %a, %b
        \\    store %po, %r [align(16)]
        \\    ret
        \\}
        \\func @k(%pa: ptr, %po: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = load.i128 %pa [align(16)]
        \\    %r0 = shl %a, 3
        \\    %q0 = ptrindex.i128 %po, 0
        \\    store %q0, %r0 [align(16)]
        \\    %r1 = shl %a, 64
        \\    %q1 = ptrindex.i128 %po, 1
        \\    store %q1, %r1 [align(16)]
        \\    %r2 = shl %a, 100
        \\    %q2 = ptrindex.i128 %po, 2
        \\    store %q2, %r2 [align(16)]
        \\    %r3 = lshr %a, 1
        \\    %q3 = ptrindex.i128 %po, 3
        \\    store %q3, %r3 [align(16)]
        \\    %r4 = lshr %a, 64
        \\    %q4 = ptrindex.i128 %po, 4
        \\    store %q4, %r4 [align(16)]
        \\    %r5 = lshr %a, 127
        \\    %q5 = ptrindex.i128 %po, 5
        \\    store %q5, %r5 [align(16)]
        \\    %r6 = ashr %a, 5
        \\    %q6 = ptrindex.i128 %po, 6
        \\    store %q6, %r6 [align(16)]
        \\    %r7 = ashr %a, 64
        \\    %q7 = ptrindex.i128 %po, 7
        \\    store %q7, %r7 [align(16)]
        \\    %r8 = ashr %a, 100
        \\    %q8 = ptrindex.i128 %po, 8
        \\    store %q8, %r8 [align(16)]
        \\    %r9 = ashr %a, 0
        \\    %q9 = ptrindex.i128 %po, 9
        \\    store %q9, %r9 [align(16)]
        \\    ret
        \\}
    ;
    const driver =
        \\#include <stdio.h>
        \\#include <stdint.h>
        \\#include <string.h>
        \\typedef unsigned __int128 u128; typedef __int128 s128;
        \\void m(const u128*,const u128*,u128*); void sl(const u128*,const u128*,u128*); void sr(const u128*,const u128*,u128*); void sa(const u128*,const u128*,u128*); void k(const u128*,u128*);
        \\static uint64_t st=0x9E3779B97F4A7C15ull; static uint64_t rnd(void){st^=st<<13;st^=st>>7;st^=st<<17;return st;}
        \\
        \\#include <signal.h>
        \\#include <unistd.h>
        \\#include <sys/wait.h>
        \\static int trap_checks(void){ int bad=0; u128 cs[4]={128,129,(u128)1<<64,~(u128)0};
        \\ for(int f=0;f<3;f++) for(int i=0;i<4;i++){ pid_t p=fork(); if(p==0){ _Alignas(16) u128 a=5,o; u128 s=cs[i]; if(f==0)sl(&a,&s,&o); else if(f==1)sr(&a,&s,&o); else sa(&a,&s,&o); _exit(0);} int st; waitpid(p,&st,0); if(!WIFSIGNALED(st)||WTERMSIG(st)!=SIGTRAP){bad++; printf("no trap f=%d i=%d\n",f,i);} }
        \\ return bad; }
        \\int main(void){ int bad=trap_checks(); long n=12;
        \\ _Alignas(16) u128 a,b,o; _Alignas(16) u128 ko[10];
        \\ for(int it=0;it<200000;it++){
        \\  a=((u128)rnd()<<64)|rnd(); if(it%7==0) a=(u128)(s128)(int64_t)rnd(); if(it%11==0) a=~(u128)0>>(rnd()%128);
        \\  b=((u128)rnd()<<64)|rnd(); if(it%3==0) b=rnd(); if(it%5==0) b=(u128)(int64_t)rnd();
        \\  m(&a,&b,&o); if(o!=a*b){bad++;} n++;
        \\  u128 s=rnd()%128; sl(&a,&s,&o); if(o!=(a<<s))bad++; sr(&a,&s,&o); if(o!=(a>>s))bad++; sa(&a,&s,&o); if(o!=(u128)((s128)a>>s))bad++; n+=3;
        \\  k(&a,ko); int ks[10]={3,64,100,1,64,127,5,64,100,0}; for(int i=0;i<10;i++){u128 e= i<3? a<<ks[i] : i<6? a>>ks[i] : (u128)((s128)a>>ks[i]); if(ko[i]!=e)bad++; n++;}
        \\ }
        \\ for(int s=0;s<128;s++){ a=((u128)0x8123456789abcdefull<<64)|0xfedcba9876543210ull; u128 ss=s; sl(&a,&ss,&o); if(o!=(a<<s))bad++; sr(&a,&ss,&o); if(o!=(a>>s))bad++; sa(&a,&ss,&o); if(o!=(u128)((s128)a>>s))bad++; n+=3;}
        \\ printf("checks=%ld bad=%d\n",n,bad); return bad!=0;}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        for (0..6) |lvl| {
            const obj = try compileModuleToObjectWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{ .opt_level = @intCast(lvl) });
            alloc.free(obj);
        }
    }
    if (builtin.os.tag != .macos or builtin.cpu.arch != .aarch64) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "driver.c", .data = driver });
    const t = target_mod.Target.aarch64_macos;
    for ([_]u8{ 0, 2, 3 }) |lvl| {
        const obj = try compileModuleToObjectWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{ .opt_level = lvl });
        defer alloc.free(obj);
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "i128.o", .data = obj });
        const cc_res = try std.process.run(alloc, std.testing.io, .{ .argv = &.{ "/usr/bin/cc", "-O1", "driver.c", "i128.o", "-o", "i128" }, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(cc_res.stdout);
        defer alloc.free(cc_res.stderr);
        try std.testing.expect(cc_res.term == .exited and cc_res.term.exited == 0);
        const run_res = try std.process.run(alloc, std.testing.io, .{ .argv = &.{"./i128"}, .cwd = .{ .dir = tmp.dir } });
        defer alloc.free(run_res.stdout);
        defer alloc.free(run_res.stderr);
        if (!(run_res.term == .exited and run_res.term.exited == 0)) {
            std.debug.print("i128 O{d}: {s}\n", .{ lvl, run_res.stdout });
            return error.TestUnexpectedResult;
        }
        try std.testing.expect(std.mem.indexOf(u8, run_res.stdout, "bad=0") != null);
    }
}

test "M05P/P6.R3 x86-64 rbx: allocated, and reserved again where an instruction needs three spill scratches" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const pipeline = @import("../opt/pipeline.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/tail_rec.hir", alloc, .limited(1 << 20));
    for ([_]target_mod.Target{ .x86_64_linux, .x86_64_windows }) |t| {
        const feats = features_mod.TargetFeatures.baselineFor(t);
        for ([_]pipeline.OptLevel{ .o0, .o2 }) |lvl| {
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try @import("../hir/verifier.zig").verify(&m, &diags, .{});
            _ = try pipeline.runWithFeatures(alloc, &m, t, feats, lvl, null);
            for (m.functions.items) |*f| {
                const name = m.symbols.resolve(f.name).?;
                var stats: X86MirStats = .{};
                const code = try compileX86Function(alloc, t, feats.x86_64, &m, f, .{ .opt_level = @backingInt(lvl) }, &stats);
                // No epilogue takes rsp from rbp (lea rsp, [rbp-n]; mov rsp, rbp).
                try std.testing.expect(std.mem.indexOf(u8, code.code, &.{ 0x48, 0x8d, 0x65 }) == null);
                try std.testing.expect(std.mem.indexOf(u8, code.code, &.{ 0x48, 0x89, 0xec, 0x5d }) == null);
                // Its behaviour is checked by the xcheck runs of the fixture on Linux and Windows.
                if (std.mem.eql(u8, name, "tr_pressure") and t.abi == .sysv and lvl == .o0) try std.testing.expectEqual(@as(u32, 1), stats.scratch_retries);
                if (std.mem.eql(u8, name, "tr_fib")) {
                    try std.testing.expectEqual(@as(u32, 0), stats.scratch_retries + stats.spill_stores);
                    // push rbp; mov rbp, rsp; push rbx: at the start, or behind the early return.
                    const at = std.mem.indexOf(u8, code.code, &.{ 0x55, 0x48, 0x89, 0xe5, 0x53 });
                    try std.testing.expect(if (lvl == .o0) at == 0 else at.? > 0);
                }
            }
        }
    }
}

test "P6.R14 multi-word sums use the carry flag, and only where the comparisons are the carries" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    // Three words of `op`; `cmp1` and `cmp2` say what the second word compares.
    const T = struct { op: []const u8, cmp0: []const u8, cmp1: []const u8, cmp2: []const u8, linked: u32 };
    for ([_]T{
        .{ .op = "add", .cmp0 = "%s0, %b0", .cmp1 = "%t1, %a1", .cmp2 = "%s1, %c0", .linked = 2 },
        .{ .op = "sub", .cmp0 = "%a0, %b0", .cmp1 = "%a1, %b1", .cmp2 = "%t1, %c0", .linked = 2 },
        .{ .op = "add", .cmp0 = "%s0, %b0", .cmp1 = "%a1, %t1", .cmp2 = "%s1, %c0", .linked = 1 }, // not the carry
        .{ .op = "sub", .cmp0 = "%a0, %b0", .cmp1 = "%b1, %a1", .cmp2 = "%t1, %c0", .linked = 1 },
    }) |c| {
        const src = try std.fmt.allocPrintSentinel(alloc,
            \\hir 0.1
            \\module @m
            \\func @f(%a0: i64, %a1: i64, %a2: i64, %b0: i64, %b1: i64, %b2: i64, %d: ptr) -> void [cc(c), export] {{
            \\entry:
            \\    %s0 = {s} %a0, %b0
            \\    %k0 = icmp.ult {s}
            \\    %c0 = booltoint.i64 %k0
            \\    %t1 = {s} %a1, %b1
            \\    %k1 = icmp.ult {s}
            \\    %x1 = booltoint.i64 %k1
            \\    %s1 = {s} %t1, %c0
            \\    %k2 = icmp.ult {s}
            \\    %x2 = booltoint.i64 %k2
            \\    %c1 = or %x1, %x2
            \\    %t2 = {s} %a2, %b2
            \\    %s2 = {s} %t2, %c1
            \\    store %d, %s0 [align(8)]
            \\    %d1 = ptradd %d, 8
            \\    store %d1, %s1 [align(8)]
            \\    %d2 = ptradd %d, 16
            \\    store %d2, %s2 [align(8)]
            \\    ret
            \\}}
        , .{ c.op, c.cmp0, c.op, c.cmp1, c.op, c.cmp2, c.op, c.op }, 0);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 8);
        defer diags.deinit();
        for ([_]target_mod.Target{ .aarch64_macos, .x86_64_linux }) |t| for ([_]u8{ 1, 2 }) |lvl| {
            var mod = try parser.parse(&ctx, src, &diags);
            defer mod.deinit();
            try @import("../hir/verifier.zig").verify(&mod, &diags, .{});
            var img = try compileModuleToImageWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{ .opt_level = lvl });
            defer img.deinit();
            const text = for (img.sections.items) |sec| {
                if (sec.kind == .text) break sec.bytes.items;
            } else unreachable;
            if (t.arch == .aarch64) {
                var n: u32 = 0;
                var i: usize = 0;
                while (i + 4 <= text.len) : (i += 4) {
                    if (std.mem.readInt(u32, text[i..][0..4], .little) & 0xbfe0fc00 == 0xba000000) n += 1; // adcs, sbcs
                }
                try std.testing.expectEqual(c.linked, n);
            } else {
                const setb = std.mem.count(u8, text, &.{ 0x0f, 0x92 }); // a carry that leaves the flags
                try std.testing.expectEqual(c.linked == 2, setb == 0);
            }
        };
    }
}

test "P6.R11 FP selects keep their own compare in a function without enough spill scratches" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    // 48 values stay live, so that all four inputs of a fused select are spilled.
    var src: std.Io.Writer.Allocating = .init(alloc);
    const w = &src.writer;
    try w.writeAll("hir 0.1\nmodule @fsel\nfunc @f(%p: ptr) -> void [cc(c), export] {\nentry:\n");
    for (0..48) |i| try w.print("    %p{d} = ptrindex.f32 %p, {d}\n    %x{d} = load.f32 %p{d} [align(4)]\n", .{ i, i, i, i });
    for (0..48) |i| try w.print("    %c{d} = fcmp.olt %x{d}, %x{d}\n    %s{d} = select %c{d}, %x{d}, %x{d}\n", .{ i, i, (i + 11) % 48, i, i, (i + 23) % 48, (i + 37) % 48 });
    for (0..48) |i| try w.print("    store %p{d}, %s{d} [align(4)]\n", .{ i, i });
    try w.writeAll("    ret\n}\n");
    var mod = try parser.parse(&ctx, src.written(), &diags);
    defer mod.deinit();
    try @import("../hir/verifier.zig").verify(&mod, &diags, .{});
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        for ([_]u8{ 0, 2 }) |lvl| {
            var stats: X86MirStats = .{};
            _ = try compileModuleToObjectWithOptions(alloc, t, features_mod.TargetFeatures.baselineFor(t), &mod, .{ .opt_level = lvl, .x86_stats = &stats });
            if (t.arch == .x86_64) try std.testing.expect(stats.scratch_retries > 0);
        }
    }
}

test "P6.R3 sibling calls: jumps on all targets at O1, calls where the frame or the stack is still needed" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/sibling_calls.hir", alloc, .limited(1 << 20));
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try @import("../hir/verifier.zig").verify(&m, &diags, .{});
    const Want = struct { name: []const u8, calls: u32, jumps: u32 };
    const wants = [_]Want{
        .{ .name = "s_a", .calls = 0, .jumps = 2 },       .{ .name = "s_b", .calls = 0, .jumps = 1 },
        .{ .name = "by_ptr", .calls = 0, .jumps = 1 },    .{ .name = "saved", .calls = 3, .jumps = 1 },
        .{ .name = "to_c", .calls = 0, .jumps = 1 },      .{ .name = "no_result", .calls = 0, .jumps = 1 },
        .{ .name = "narrow", .calls = 1, .jumps = 0 },    .{ .name = "wide_args", .calls = 1, .jumps = 0 },
        .{ .name = "own_frame", .calls = 1, .jumps = 0 }, .{ .name = "other_value", .calls = 1, .jumps = 0 },
        .{ .name = "f_even", .calls = 0, .jumps = 1 },
    };
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        for (m.functions.items) |*f| {
            const w = for (wants) |w| {
                if (std.mem.eql(u8, w.name, m.symbols.resolve(f.name).?)) break w;
            } else continue;
            const feats = features_mod.TargetFeatures.baselineFor(t);
            const regs = RegInfo.forTarget(t);
            var mf = if (t.arch == .aarch64)
                (try selectA64(alloc, t, feats, &m, f, .{ .opt_level = 1 }, regs))[0]
            else blk: {
                var mf = try x64_isel.selectFunction(alloc, t, feats.x86_64, &m, f, false);
                _ = try regalloc.allocateWithRegs(alloc, t, regs, &mf, .linear_scan);
                break :blk mf;
            };
            defer mf.deinit();
            _ = mir_peephole.run(&mf, mir_peephole.DefaultPolicy{});
            _ = try jump_thread.run(alloc, &mf, false, false);
            const n = try tail_call.run(alloc, &mf, if (t.arch == .aarch64) a64_abi.caller_saved_gpr_mask else regs.caller_saved_gpr);
            var calls: u32 = 0;
            for (mf.block_order.items) |b| for (mf.blocks.items[b.toIndex().?].insts.items) |iid| {
                const inst = mf.insts.items[iid.toIndex().?];
                if (inst.is_call and !inst.is_terminator) calls += 1;
            };
            errdefer std.debug.print("{s} {t}: {d} calls, {d} jumps\n", .{ w.name, t.arch, calls, n });
            try std.testing.expectEqual(w.jumps, n);
            try std.testing.expectEqual(w.calls, calls);
            try std.testing.expectEqual(w.calls > 0, mf.has_calls);
        }
    }
}

test "P6.R3 early returns: the prologue moves behind them unless they need the frame" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/early_return.hir", alloc, .limited(1 << 20));
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| for ([_]u8{ 1, 2 }) |level| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try @import("../hir/verifier.zig").verify(&m, &diags, .{});
        for (m.functions.items) |*f| {
            if (f.is_declaration) continue;
            const name = m.symbols.resolve(f.name).?;
            const feats = features_mod.TargetFeatures.baselineFor(t);
            const regs = RegInfo.forTarget(t);
            const opts: AotOptions = .{ .opt_level = level };
            var mf = if (t.arch == .aarch64)
                (try selectA64(alloc, t, feats, &m, f, opts, regs))[0]
            else blk: {
                var mf = try x64_isel.selectFunction(alloc, t, feats.x86_64, &m, f, false);
                _ = try branch_fuse.run(alloc, &mf, X64FusePolicy{ .fp_selects = true });
                try shrink_wrap.split(alloc, &mf);
                _ = try regalloc.allocateWithRegs(alloc, t, regs, &mf, if (level == 1) .linear_scan else .priority_backtracking);
                break :blk mf;
            };
            defer mf.deinit();
            _ = mir_peephole.run(&mf, mir_peephole.DefaultPolicy{});
            _ = try jump_thread.run(alloc, &mf, false, false);
            const stack_op: u16 = if (t.arch == .aarch64) @intCast(@backingInt(selector.AArch64Op.load_in_stack)) else @intCast(@backingInt(x64_isel.X86Op.load_in_stack));
            const early = try shrink_wrap.check(alloc, &mf, regs.callee_gpr, regs.callee_fp, &.{stack_op});
            errdefer std.debug.print("{s} {t} {t} O{d}\n", .{ name, t.arch, t.abi, level });
            if (std.mem.eql(u8, name, "er_many")) continue; // depends on the number of registers
            const stays = std.mem.eql(u8, name, "er_stack") or std.mem.eql(u8, name, "er_frame");
            try std.testing.expectEqual(stays, early == null);
            const e = early orelse continue;
            try std.testing.expect(e[mf.block_order.items[0].toIndex().?] and !e[mf.prologue_at.?.toIndex().?]);
        }
    };
}

test "P6.R8 parameters stay in their argument registers in front of an early return" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    for ([_]target_mod.Target{ .x86_64_linux, .x86_64_windows }) |t| {
        var m = try parser.parse(&ctx,
            \\hir 0.1
            \\module @t
            \\extern func @ext(%x: i64) -> i64 [cc(c)]
            \\func @f(%x: i64, %y: i64, %z: i64) -> i64 [cc(c), export] {
            \\entry:
            \\    %lt = icmp.slt %y, %x
            \\    branch %lt, rec, base
            \\base:
            \\    ret %z
            \\rec:
            \\    %y1 = sub %y, 1
            \\    %a = call @f(%y1, %z, %x)
            \\    %b = call @ext(%a)
            \\    %r = add %b, %x
            \\    ret %r
            \\}
        , &diags);
        defer m.deinit();
        try @import("../hir/verifier.zig").verify(&m, &diags, .{});
        const f = for (m.functions.items) |*f| {
            if (!f.is_declaration) break f;
        } else unreachable;
        const regs = RegInfo.forTarget(t);
        var mf = try x64_isel.selectFunction(alloc, t, features_mod.TargetFeatures.baselineFor(t).x86_64, &m, f, false);
        defer mf.deinit();
        _ = try branch_fuse.run(alloc, &mf, X64FusePolicy{ .fp_selects = true });
        try shrink_wrap.split(alloc, &mf);
        _ = try regalloc.allocateWithRegs(alloc, t, regs, &mf, .priority_backtracking);
        _ = mir_peephole.run(&mf, mir_peephole.DefaultPolicy{});
        for (mf.blocks.items[mf.block_order.items[0].toIndex().?].insts.items) |iid| {
            const inst = mf.insts.items[iid.toIndex().?];
            if (inst.op != .copy) continue;
            const o = mf.instOperands(iid);
            try std.testing.expect(std.meta.eql(o[0].kind, o[1].kind));
        }
    }
}

test "P6.R16b AArch64: select arms without a register, one compare for its neighbours, constants in one instruction" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%x: i64, %y: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %c = icmp.ult %x, %y
        \\    %a = select %c, %x, 0
        \\    %b = add %a, 1
        \\    %r = select %c, %b, %a
        \\    ret %r
        \\}
        \\func @g() -> i64 [cc(c), export] {
        \\entry:
        \\    ret -5
        \\}
        \\func @h() -> i64 [cc(c), export] {
        \\entry:
        \\    ret 1085102592571150095
        \\}
        \\func @k(%x: i8 [zeroext]) -> i8 [zeroext] [cc(c), export] {
        \\entry:
        \\    %y = add %x, 7
        \\    ret %y
        \\}
    ;
    // Encodings from clang's assembler.
    const wants = [_][]const u32{
        &.{ 0xeb01001f, 0x9a9f3002, 0x9a822440 }, // cmp x0, x1; csel x2, x0, xzr, lo; cinc x0, x2, lo
        &.{ 0x92800080, 0xd65f03c0 }, // mov x0, #-5
        &.{ 0xb200cfe0, 0xd65f03c0 }, // orr x0, xzr, #0x0f0f0f0f0f0f0f0f
        &.{ 0x11001c00, 0x53001c00, 0xd65f03c0 }, // add w0, w0, #7; uxtb w0, w0: extended once
    };
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    const t = target_mod.Target.aarch64_linux;
    const feats = features_mod.TargetFeatures.baselineFor(t);
    _ = try pipeline.runWithFeatures(alloc, &m, t, feats, .o2, null);
    const obj = try compileModuleToObjectWithOptions(alloc, t, feats, &m, .{ .opt_level = 2 });
    defer alloc.free(obj);
    for (wants, 0..) |want, k| {
        if (std.mem.indexOf(u8, obj, std.mem.sliceAsBytes(want)) == null) {
            std.debug.print("function {d}: missing code\n", .{k});
            return error.TestUnexpectedResult;
        }
    }
}

test "P6.X x86-64: three selects share one compare until something changes it, a 128/64-bit step is one div" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @one(%x: i64, %y: i64, %u: i64, %v: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %c = icmp.ult %x, %y
        \\    %a = select %c, %u, %v
        \\    %b = select %c, %v, %x
        \\    %d = select %c, %y, %u
        \\    %e = xor %a, %b
        \\    %r = xor %e, %d
        \\    ret %r
        \\}
        \\func @two(%x: i64, %y: i64, %u: i64, %v: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %c = icmp.ult %x, %y
        \\    %a = select %c, %u, %v
        \\    %k = add %a, %v
        \\    %b = select %c, %k, %x
        \\    ret %b
        \\}
        \\func @pair(%x: i64, %y: i64, %u: i64, %v: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %c = icmp.ult %x, %y
        \\    %a = select %c, %u, %v
        \\    %b = select %c, %v, %x
        \\    %r = xor %a, %b
        \\    ret %r
        \\}
        \\func @mod(%x: i64, %y: i64, %m: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %a = zext.i128 %x
        \\    %b = zext.i128 %y
        \\    %p = mul %a, %b
        \\    %d = zext.i128 %m
        \\    %q = urem %p, %d
        \\    %r = trunc.i64 %q
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    const t = target_mod.Target.x86_64_linux;
    const feats = features_mod.TargetFeatures.baselineFor(t);
    _ = try pipeline.runWithFeatures(alloc, &m, t, feats, .o2, null);
    try std.testing.expect(m.div_step.isValid());
    // P6.VX: the step has one call here. Its body must not move there: the call is one `div`.
    for ([_]pipeline.OptLevel{ .o1, .o2, .o3, .os, .oz }) |level| {
        var ctx2 = context.Context.init(alloc, .{});
        defer ctx2.deinit() catch unreachable;
        var m2 = try parser.parse(&ctx2, src, &diags);
        defer m2.deinit();
        try verifier.verify(&m2, &diags, .{});
        _ = try pipeline.runWithFeatures(alloc, &m2, t, feats, level, null);
        var steps: usize = 0;
        for (m2.functions.items) |*f| for (f.insts.items, 0..) |inst, i| {
            if (!inst.alive or @import("../hir/opcodes.zig").fromId(inst.opcode) != .call) continue;
            const x = f.instExtra(@fromBackingInt(@as(u32, @intCast(i)))) orelse continue;
            if (x == .symbol and ids.SymbolId.eql(x.symbol, m2.div_step)) steps += 1;
        };
        try std.testing.expect(steps > 0);
    }
    for (m.functions.items) |*f| {
        const name = m.symbols.resolve(f.name).?;
        var stats: X86MirStats = .{};
        var code = try compileX86Function(alloc, t, feats.x86_64, &m, f, .{ .opt_level = 2 }, &stats);
        defer code.deinit();
        // `cmp rdi, rsi`; no boolean (`setb`) is made.
        const cmps = std.mem.count(u8, code.code, &.{ 0x48, 0x39, 0xf7 });
        if (std.mem.eql(u8, name, "one")) try std.testing.expectEqual(@as(usize, 1), cmps);
        if (std.mem.eql(u8, name, "two")) try std.testing.expectEqual(@as(usize, 2), cmps); // the addition is in between
        if (std.mem.eql(u8, name, "one") or std.mem.eql(u8, name, "two")) try std.testing.expect(std.mem.indexOf(u8, code.code, &.{ 0x0f, 0x92 }) == null);
        if (std.mem.eql(u8, name, "pair")) { // shared at the size levels only
            try std.testing.expectEqual(@as(usize, 2), cmps);
            var small = try compileX86Function(alloc, t, feats.x86_64, &m, f, .{ .opt_level = 4 }, &stats);
            defer small.deinit();
            try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, small.code, &.{ 0x48, 0x39, 0xf7 }));
        }
        for (code.fixups) |r| try std.testing.expect(!std.mem.eql(u8, r.symbol_name, "__hadron_div_step"));
    }
}

test "P6.R16c Apple M: a compare and its select in a loop share a 64-byte line" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const t = target_mod.Target.aarch64_macos;
    var split: [2]u32 = .{ 0, 0 };
    var pairs: [2]u32 = .{ 0, 0 };
    // One more instruction in front of the pair each time: every position of a line.
    for (0..16) |fill| for (&split, &pairs, [_]features_mod.Tune{ .apple_m, .generic }) |*n_split, *n_pairs, tune| {
        var src: std.ArrayList(u8) = .empty;
        defer src.deinit(alloc);
        try src.appendSlice(alloc,
            \\hir 0.1
            \\module @t
            \\func @f(%x: f64, %y: f64, %n: i64) -> f64 [cc(c), export] {
            \\entry:
            \\    jump lp(0, %x)
            \\lp(%i: i64, %v0: f64):
            \\
        );
        for (0..fill) |i| {
            var line: [64]u8 = undefined;
            try src.appendSlice(alloc, try std.fmt.bufPrint(&line, "    %v{d} = fadd %v{d}, %y\n", .{ i + 1, i }));
        }
        var line: [128]u8 = undefined;
        try src.appendSlice(alloc, try std.fmt.bufPrint(&line, "    %c = fcmp.olt %v{d}, %y\n    %m = select %c, %y, %v{d}\n", .{ fill, fill }));
        try src.appendSlice(alloc,
            \\    %i1 = add %i, 1
            \\    %go = icmp.slt %i1, %n
            \\    branch %go, lp(%i1, %m), done
            \\done:
            \\    ret %m
            \\}
            \\
        );
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 32);
        defer diags.deinit();
        var m = try parser.parse(&ctx, src.items, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        var feats = features_mod.TargetFeatures.baselineFor(t);
        feats.aarch64.tune = tune;
        var img = try compileModuleToImageWithOptions(alloc, t, feats, &m, .{ .opt_level = 2 });
        defer img.deinit();
        const text = &img.sections.items[0];
        if (tune == .apple_m) try std.testing.expectEqual(@as(u32, 64), text.align_bytes);
        const words = std.mem.bytesAsSlice(u32, text.bytes.items);
        for (words[1..], 1..) |w, i| {
            // fcsel d, d, d, cond behind fcmp d, d
            if (w & 0xffe0_0c00 != 0x1e60_0c00 or words[i - 1] & 0xffe0_fc1f != 0x1e60_2000) continue;
            n_pairs.* += 1;
            if (i % 16 == 0) n_split.* += 1;
        }
    };
    try std.testing.expect(pairs[0] >= 16 and pairs[1] >= 16);
    try std.testing.expectEqual(@as(u32, 0), split[0]);
    try std.testing.expect(split[1] > 0);
}

test "M06/R01 addresses of extern symbols come from the GOT where a shared library may hold them" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    const src =
        \\hir 0.1
        \\module @t
        \\extern func @far(%a: i32, ...) -> i32 [cc(c)]
        \\extern global @there: i32
        \\global @here: i32 = 1
        \\func @near(%p: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = addr @far
        \\    store %p, %a
        \\    %b = addr @there
        \\    store %p, %b
        \\    %c = addr @here
        \\    store %p, %c
        \\    %d = addr @near
        \\    store %p, %d
        \\    ret
        \\}
    ;
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try @import("../hir/verifier.zig").verify(&m, &diags, .{});
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| for ([_]u8{ 0, 2 }) |level| for ([_]bool{ false, true }) |pic| {
        var img = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = level, .pic = pic, .unwind_tables = false });
        defer img.deinit();
        var got: [4]bool = @splat(false);
        for (img.fixups.items) |f| {
            const name = img.symbols.items[f.target_symbol].name;
            const at = for ([_][]const u8{ "far", "there", "here", "near" }, 0..) |n, i| {
                if (std.mem.eql(u8, n, name)) break i;
            } else continue;
            got[at] = switch (f.kind) {
                .aarch64_got_load_page21, .aarch64_got_load_pageoff12, .x86_64_gotpcrel => true,
                else => false,
            };
        }
        const arm = t.arch == .aarch64;
        const is_elf = t.object_format == .elf;
        // In a shared library (M06/R02a) whatever is exported too; `here` never leaves the file.
        try std.testing.expectEqual([4]bool{ arm or is_elf, arm or (pic and is_elf), false, pic and is_elf }, got);
    };
}

test "M06/R01 tailcall leaves no call at any level, or is refused by name" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const pipeline = @import("../opt/pipeline.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    const nine = "%a: i64, %b: i64, %c: i64, %d: i64, %e: i64, %f: i64, %g: i64, %h: i64, %i: i64";
    const Case = struct { decls: []const u8, params: []const u8, result: []const u8, body: []const u8, refused: []const target_mod.Abi = &.{} };
    const all = [_]target_mod.Abi{ .sysv, .win64, .apple_arm64, .aapcs64 };
    for ([_]Case{
        // The stack arguments change places; the frame is exposed; the callee is private and small.
        .{ .decls = "extern func @g(" ++ nine ++ ") -> i64 [cc(c)]", .params = nine, .result = "i64", .body = "    %s = stackalloc.i64 1\n    store %s, %a\n    tailcall @g(%i, %h, %g, %f, %e, %d, %c, %b, %a)" },
        .{ .decls = "func @g(%a: i64) -> i64 [cc(c)] {\nentry:\n    ret 5\n}", .params = "%a: i64", .result = "i64", .body = "    tailcall @g(%a)" },
        .{ .decls = "extern func @g(%a: i64) -> struct<i64, i64, i64> [cc(c)]", .params = "%a: i64", .result = "struct<i64, i64, i64>", .body = "    %p = addr @g\n    tailcall.indirect %p(%a)" },
        .{ .decls = "extern func @g(%a: ptr, ...) -> i32 [cc(c)]", .params = "%a: ptr", .result = "i32", .body = "    tailcall @g(%a, f64:1.5)", .refused = &.{.apple_arm64} },
        .{ .decls = "extern func @g(" ++ nine ++ ") -> i64 [cc(c)]", .params = "%a: i64", .result = "i64", .body = "    tailcall @g(%a, 1, 2, 3, 4, 5, 6, 7, 8)", .refused = &all },
        .{ .decls = "extern func @g(%a: struct<i64, i64, i64>) -> i64 [cc(c)]", .params = "%a: struct<i64, i64, i64>", .result = "i64", .body = "    tailcall @g(%a)", .refused = &.{ .win64, .apple_arm64, .aapcs64 } },
    }, 0..) |c, k| for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| for ([_]pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |level| {
        errdefer std.debug.print("case {d} {t} {t} {t}\n", .{ k, t.arch, t.abi, level });
        const src = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t\n{s}\nfunc @f({s}) -> {s} [cc(c), export] {{\nentry:\n{s}\n}}\n", .{ c.decls, c.params, c.result, c.body });
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        errdefer for (diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
        try @import("../hir/verifier.zig").verify(&m, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(t);
        const made: AotError!image.EncodedImage = if (pipeline.runWithFeatures(alloc, &m, t, feats, level, null)) |_|
            compileModuleToImageWithOptions(alloc, t, feats, &m, .{ .opt_level = @backingInt(level) })
        else |err| if (err == error.UnsupportedTailCall) error.UnsupportedTailCall else return err;
        if (std.mem.findScalar(target_mod.Abi, c.refused, t.abi) != null) {
            try std.testing.expectError(error.UnsupportedTailCall, made);
            const who = if (m.refused_tail.isValid()) m.refused_tail else refusedTailCall(alloc, t, feats, &m);
            try std.testing.expectEqualStrings("f", m.symbols.resolve(who).?);
            continue;
        }
        var img = try made;
        defer img.deinit();
        const code = img.sections.items[0].bytes.items;
        for (img.fixups.items) |f| switch (f.kind) {
            .aarch64_branch26 => try std.testing.expectEqual(0b000101, std.mem.readInt(u32, code[@intCast(f.offset)..][0..4], .little) >> 26),
            .x86_64_plt32 => try std.testing.expectEqual(0xe9, code[@intCast(f.offset - 1)]),
            else => {},
        };
    };
}

test "M06/R02 thread-local variables: models, sections, alignment" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    const src =
        \\hir 0.1
        \\module @t
        \\extern global @far: i32 [tls]
        \\global @near: i32 [tls] = 3
        \\global @zero: i64 [align(16), tls, export] = zero
        \\func @f(%p: ptr) -> void [cc(c), export] {
        \\entry:
        \\    %a = addr @far
        \\    store %p, %a
        \\    %b = addr @near
        \\    store %p, %b
        \\    %c = addr @zero
        \\    store %p, %c
        \\    ret
        \\}
    ;
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try @import("../hir/verifier.zig").verify(&m, &diags, .{});
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| for ([_]u8{ 0, 2 }) |level| for ([_]bool{ false, true }) |pic| {
        var img = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = level, .pic = pic, .unwind_tables = false });
        defer img.deinit();
        const arm = t.arch == .aarch64;
        const shared = pic and t.object_format == .elf;
        const inside: image.FixupKind = if (t.object_format == .macho) .aarch64_tlvp_page21 else if (t.object_format == .coff) .x86_64_secrel32 else if (shared) (if (arm) .aarch64_tlsdesc_page21 else .x86_64_tlsgd) else if (arm) .aarch64_tprel_hi12 else .x86_64_tpoff32;
        const outside: image.FixupKind = if (t.object_format != .elf or shared) inside else if (arm) .aarch64_gottprel_page21 else .x86_64_gottpoff;
        for ([_][]const u8{ "far", "near", "zero" }, [_]image.FixupKind{ outside, inside, inside }) |name, want| {
            const found = for (img.fixups.items) |f| {
                if (f.kind == want and std.mem.eql(u8, img.symbols.items[f.target_symbol].name, name)) break true;
            } else false;
            try std.testing.expect(found);
            for (img.symbols.items) |s| if (std.mem.eql(u8, s.name, name)) try std.testing.expect(s.is_tls);
        }
        for (img.sections.items) |s| try std.testing.expect(s.kind == .text or s.kind == .tdata or s.kind == .tbss or s.kind == .tvars);
        _ = try switch (t.object_format) {
            .macho => @import("../object/macho.zig").writeObject(alloc, &img),
            .elf => @import("../object/elf.zig").writeObject(alloc, &img),
            else => @import("../object/coff.zig").writeObject(alloc, &img),
        };
    };
    var wide = try parser.parse(&ctx, "hir 0.1\nmodule @t\nglobal @x: i32 [align(32), tls] = 3\n", &diags);
    defer wide.deinit();
    try @import("../hir/verifier.zig").verify(&wide, &diags, .{});
    try std.testing.expectError(error.UnsupportedTlsAlignment, compileModuleToImageWithOptions(alloc, .aarch64_macos, .baselineFor(.aarch64_macos), &wide, .{}));
    var ok = try compileModuleToImageWithOptions(alloc, .aarch64_linux, .baselineFor(.aarch64_linux), &wide, .{});
    ok.deinit();
}

test "M06/R02c unwind sections of the formats, and none on request" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    const src =
        \\hir 0.1
        \\module @t
        \\extern func @g(%x: i64) -> i64 [cc(c)]
        \\func @leaf(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    ret %x
        \\}
        \\func @f(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %a = call @g(%x)
        \\    %b = add %a, %x
        \\    ret %b
        \\}
        \\func @h(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %a = call @g(%x)
        \\    %b = add %a, 1
        \\    ret %b
        \\}
    ;
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try @import("../hir/verifier.zig").verify(&m, &diags, .{});
    const Kind = image.SectionKind;
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }, [_][]const Kind{
        &.{ .text, .compact_unwind, .eh_frame }, &.{ .text, .eh_frame }, &.{ .text, .eh_frame }, &.{ .text, .xdata, .pdata },
    }) |t, kinds| {
        var with = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = 2 });
        defer with.deinit();
        var without = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = 2, .unwind_tables = false });
        defer without.deinit();
        try std.testing.expectEqual(kinds.len, with.sections.items.len);
        for (kinds, with.sections.items) |k, s| try std.testing.expectEqual(k, s.kind);
        try std.testing.expectEqual(@as(usize, 1), without.sections.items.len);
        try std.testing.expectEqualSlices(u8, without.sections.items[0].bytes.items, with.sections.items[0].bytes.items);
        if (t.object_format == .macho) {
            const e = with.sections.items[1].bytes.items;
            for ([_]u32{ 0x0200_0000, 0x0300_0000, 0x0400_0000 }, 0..) |code, i| try std.testing.expectEqual(code, std.mem.readInt(u32, e[32 * i + 12 ..][0..4], .little));
        }
        const object = try compileModuleToObjectWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = 2 });
        if (t.object_format == .elf) {
            // No table refers to an exported name, which a shared library could not resolve.
            const o = try @import("../object/elf_read.zig").parse(alloc, object);
            var n: usize = 0;
            for (o.sections) |s| if (std.mem.eql(u8, s.name, ".eh_frame")) for (s.relocs) |r| {
                try std.testing.expectEqual(@as(u4, 3), o.symbols[r.symbol].kind);
                n += 1;
            };
            try std.testing.expectEqual(@as(usize, 3), n);
        }
    }
}

test "M06/R02c a check in front of a delayed prologue and one behind it trap in places of their own" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    const src =
        \\hir 0.1
        \\module @t
        \\extern func @g(%x: i64) -> i64 [cc(c)]
        \\func @f(%x: i64, %y: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %q = udiv %x, %y
        \\    %c = icmp.eq %q, 7
        \\    branch %c, out, work
        \\out:
        \\    ret %q
        \\work:
        \\    %a = call @g(%q)
        \\    %b = udiv %y, %a
        \\    ret %b
        \\}
    ;
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try @import("../hir/verifier.zig").verify(&m, &diags, .{});
    var out = try compileA64(alloc, .aarch64_linux, .baselineFor(.aarch64_linux), &m, &m.functions.items[1], .{ .opt_level = 2 }, RegInfo.forTargetTwoScratch(.aarch64_linux));
    defer out.deinit();
    var states: [2]unwind.State = undefined;
    var n: usize = 0;
    var at: u32 = 0;
    while (at < out.code.len) : (at += 4) if (std.mem.readInt(u32, out.code[at..][0..4], .little) == 0xd420_0020) { // brk #1
        states[n] = out.unwind.stateAt(at);
        n += 1;
    };
    try std.testing.expectEqual(@as(usize, 2), n);
    try std.testing.expect(states[0].eql(out.unwind.initial) and states[1].eql(out.unwind.framed));
    try std.testing.expect(!out.unwind.framed.eql(out.unwind.initial));
}

/// The rows of a line program as `address line:column file` with relative addresses, one per line.
fn testLines(alloc: std.mem.Allocator, b: []const u8) ![]const u8 {
    var out: std.Io.Writer.Allocating = .init(alloc);
    const len = std.mem.readInt(u32, b[0..4], .little);
    try std.testing.expectEqual(b.len, len + 4);
    var at: usize = 10 + std.mem.readInt(u32, b[6..10], .little);
    const Uleb = struct {
        fn read(bytes: []const u8, pos: *usize, signed: bool) i64 {
            var x: u64 = 0;
            var shift: u6 = 0;
            while (true) {
                const c = bytes[pos.*];
                pos.* += 1;
                x |= @as(u64, c & 0x7f) << shift;
                shift += 7;
                if (c < 0x80) return if (signed and c & 0x40 != 0) @bitCast(x | @as(u64, std.math.maxInt(u64)) << shift) else @bitCast(x);
            }
        }
    }.read;
    var addr: i64 = 0;
    var line: i64 = 1;
    var col: i64 = 0;
    var file: i64 = 1;
    while (at < b.len) {
        const op = b[at];
        at += 1;
        switch (op) {
            0 => {
                if (b[at + 1] == 1) {
                    try out.writer.print("end {d}\n", .{addr});
                    addr = 0;
                    line = 1;
                    col = 0;
                    file = 1;
                }
                at += 1 + b[at];
            },
            2 => addr += Uleb(b, &at, false),
            3 => line += Uleb(b, &at, true),
            4 => file = Uleb(b, &at, false),
            5 => col = Uleb(b, &at, false),
            10 => try out.writer.writeAll("body "),
            13...255 => {
                addr += (op - 13) / 14;
                line += @as(i64, (op - 13) % 14) - 5;
                try out.writer.print("{d} {d}:{d} {d}\n", .{ addr, line, col, file });
            },
            else => return error.UnknownOpcode,
        }
    }
    return out.written();
}

test "M06/R02 line tables: rows, no influence on code, none when not asked for" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    const with =
        \\hir 0.1
        \\module @t
        \\file 1 "a.x"
        \\file 4 "b.x"
        \\func @f(%a: i64, %b: i64) -> i64 [cc(c), export, loc(1, 10, 1)] {
        \\entry:
        \\    %q = mul %a, %b [loc(11, 9)]
        \\    %r = xor %q, %a [loc(4, 300, 2)]
        \\    ret %r [loc(12, 5)]
        \\}
        \\func @g(%a: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %q = add %a, 1
        \\    ret %q
        \\}
    ;
    const without = "hir 0.1\nmodule @t\nfunc @f(%a: i64, %b: i64) -> i64 [cc(c), export] {\nentry:\n    %q = mul %a, %b\n    %r = xor %q, %a\n    ret %r\n}\nfunc @g(%a: i64) -> i64 [cc(c), export] {\nentry:\n    %q = add %a, 1\n    ret %q\n}\n";
    var m = try parser.parse(&ctx, with, &diags);
    defer m.deinit();
    var plain = try parser.parse(&ctx, without, &diags);
    defer plain.deinit();
    for ([_]*module_mod.Module{ &m, &plain }) |x| try @import("../hir/verifier.zig").verify(x, &diags, .{});
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| {
        errdefer std.debug.print("{t} {t}\n", .{ t.arch, t.abi });
        var a = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = 0 });
        defer a.deinit();
        var b = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &plain, .{ .opt_level = 0 });
        defer b.deinit();
        var c = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = 0, .line_tables = false });
        defer c.deinit();
        for ([_]*image.EncodedImage{ &b, &c }) |o| {
            for (o.sections.items) |s| try std.testing.expect(!s.kind.isDebug());
            try std.testing.expectEqualSlices(u8, a.sections.items[0].bytes.items, o.sections.items[0].bytes.items);
        }
        var seen: u32 = 0;
        for (a.sections.items) |s| switch (s.kind) {
            .debug_line => {
                seen += 1;
                const text = try testLines(alloc, s.bytes.items);
                const want = if (t.arch == .aarch64) "body 0 11:9 1\n4 300:2 2\n8 12:5 1\nend 12\n" else "body 0 11:9 1\n4 300:2 2\n10 12:5 1\nend 11\n";
                try std.testing.expectEqualStrings(want, text);
            },
            .codeview => {
                seen += 1;
                try std.testing.expectEqual(@as(u32, 4), std.mem.readInt(u32, s.bytes.items[0..4], .little));
                try std.testing.expect(std.mem.find(u8, s.bytes.items, "a.x\x00b.x\x00") != null);
            },
            else => {},
        };
        try std.testing.expectEqual(@as(u32, 1), seen);
    }
}

test "M06/R02 stack maps: a record per call with roots, none without" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    const src =
        \\hir 0.1
        \\module @t
        \\extern func @g(%x: i64) -> i64 [cc(c)]
        \\func @f(%x: i64, %p: ptr, %q: ptr) -> i64 [cc(c), export] {
        \\entry:
        \\    %a, %p1, %q1 = call @g(%x) [roots(%p, %q)]
        \\    %b = call @g(%a) [roots()]
        \\    %c, %q2 = call @g(%b) [roots(%q1)]
        \\    %d = load.i64 %q2
        \\    %e = add %c, %d
        \\    ret %e
        \\}
    ;
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows }) |t| for ([_]u8{ 0, 1, 2 }) |level| {
        for ([_]bool{ true, false }) |with| {
            const text = if (with) src else "hir 0.1\nmodule @t\nextern func @g(%x: i64) -> i64 [cc(c)]\nfunc @f(%x: i64) -> i64 [cc(c), export] {\nentry:\n    %a = call @g(%x)\n    %b = add %a, 1\n    ret %b\n}\n";
            var diags = diag.DiagnosticBag.init(alloc, 8);
            var m = try parser.parse(&ctx, text, &diags);
            defer m.deinit();
            try @import("../hir/verifier.zig").verify(&m, &diags, .{});
            var img = try compileModuleToImageWithOptions(alloc, t, .baselineFor(t), &m, .{ .opt_level = level });
            defer img.deinit();
            const map: ?[]const u8 = for (img.sections.items) |*s| {
                if (s.kind == .stack_map) break s.bytes.items;
            } else null;
            if (!with) {
                try std.testing.expect(map == null);
                continue;
            }
            const w = try alloc.alloc(u32, @divExact(map.?.len, 4));
            @memcpy(std.mem.sliceAsBytes(w), map.?);
            try std.testing.expectEqualSlices(u32, &.{ stack_map.magic, 4 * (4 + 3 * 4 + 3), 1, 3 }, w[0..4]);
            var at: usize = 4;
            for ([_]u32{ 2, 0, 1 }) |n| {
                const size = w[at + 1];
                const ret = w[at + 2];
                try std.testing.expect(size % 16 == 0 and ret + 8 <= size);
                try std.testing.expectEqual(n, w[at + 3]);
                for (w[at + 4 ..][0..n]) |o| try std.testing.expect(o % 8 == 0 and o + 8 <= ret);
                at += 4 + n;
            }
            try std.testing.expectEqual(w.len, at);
        }
    };
}
