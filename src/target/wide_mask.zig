//! P6.R5: lane masks of 256-bit compares on AVX2 targets. A `vec<N, bool>` type says nothing about the
//! width of its lanes; a mask whose definition compares two 256-bit vectors is held in one `ymm`
//! register with the lanes of that compare. Only `vselect` of 256-bit values, `reduce.any` and `reduce.all` read such a mask; the
//! legalizer (`opt/expand.zig`) splits functions that do anything else with one.
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const addr_fold = @import("addr_fold.zig");

/// Total size of a vector of whole-byte lanes; 0 for everything else.
pub fn vecBits(pool: *const types.TypePool, ty: ids.TypeId) u32 {
    const d = pool.get(ty) orelse return 0;
    if (d != .vec) return 0;
    const lane: u32 = switch (pool.get(d.vec.elem) orelse return 0) {
        .i8 => 8,
        .i16 => 16,
        .i32, .f32 => 32,
        .i64, .f64 => 64,
        else => return 0,
    };
    return lane * d.vec.lanes;
}

pub fn isCompare(op: opcodes.Opcode) bool {
    return switch (op) {
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => true,
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord => true,
        .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => true,
        else => false,
    };
}

/// Whether `v` is the mask of a 256-bit compare.
pub fn is(pool: *const types.TypePool, func: *const module_mod.Function, v: ids.ValueId) bool {
    const val = func.values.items[v.toIndex().?];
    if (val.def != .inst_result) return false;
    const d = pool.get(val.ty) orelse return false;
    if (d != .vec or (pool.get(d.vec.elem) orelse return false) != .bool) return false;
    const iid = val.def.inst_result.inst;
    if (!isCompare(opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) orelse return false)) return false;
    var buf: [2]module_mod.Operand = undefined;
    for (addr_fold.instOps(func, iid, &buf) orelse return false) |o| {
        if (o == .value) return vecBits(pool, func.values.items[o.value.toIndex().?].ty) == 256;
    }
    return false;
}
