const std = @import("std");
const gen = @import("opcodes_gen");

pub const schema_version = gen.schema_version;
pub const hir_version = gen.hir_version;
pub const Family = gen.Family;
pub const SyntaxKind = gen.SyntaxKind;
pub const ResultCount = gen.ResultCount;
pub const Capability = gen.Capability;
pub const Opcode = gen.Opcode;
pub const OpcodeInfo = gen.OpcodeInfo;
pub const table = gen.table;
pub const lookup = gen.lookup;
pub const fromId = gen.fromId;
pub const info = gen.info;

pub const SplitMnemonic = struct {
    op: Opcode,
    type_suffix: ?[]const u8,
};

/// Resolves an opcode token like `add`, `icmp.ult`, `const.i32`, or `fptosi.saturating.i32`.
/// Exact mnemonic match is tried first; otherwise splits at the last `.` to extract `T`.
pub fn resolveMnemonic(raw: []const u8) ?SplitMnemonic {
    if (lookup(raw)) |exact| {
        const meta = info(exact);
        if (meta.has_type_param) return null;
        return .{ .op = exact, .type_suffix = null };
    }

    if (std.mem.lastIndexOfScalar(u8, raw, '.')) |dot| {
        const base = raw[0..dot];
        const suffix = raw[dot + 1 ..];
        if (suffix.len == 0) return null;
        if (lookup(base)) |op| {
            const meta = info(op);
            if (!meta.has_type_param) return null;
            return .{ .op = op, .type_suffix = suffix };
        }
    }

    return null;
}

test "generated opcode schema integrity and resolution" {
    try std.testing.expectEqualStrings("0.1", schema_version);
    try std.testing.expectEqualStrings("0.1", hir_version);
    try std.testing.expect(table.len > 100);

    for (table) |entry| {
        try std.testing.expectEqual(entry.op, lookup(entry.mnemonic).?);
        try std.testing.expectEqual(entry.op, fromId(entry.id).?);
        try std.testing.expectEqual(entry.id, info(entry.op).id);
    }

    const r_add = resolveMnemonic("add").?;
    try std.testing.expectEqual(Opcode.add, r_add.op);
    try std.testing.expectEqual(@as(?[]const u8, null), r_add.type_suffix);

    const r_const = resolveMnemonic("const.i32").?;
    try std.testing.expectEqual(Opcode.const_op, r_const.op);
    try std.testing.expectEqualStrings("i32", r_const.type_suffix.?);

    const r_sat = resolveMnemonic("fptosi.saturating.i64").?;
    try std.testing.expectEqual(Opcode.fptosi_saturating, r_sat.op);
    try std.testing.expectEqualStrings("i64", r_sat.type_suffix.?);

    const r_icmp = resolveMnemonic("icmp.ult").?;
    try std.testing.expectEqual(Opcode.icmp_ult, r_icmp.op);
    try std.testing.expectEqual(@as(?[]const u8, null), r_icmp.type_suffix);

    // Missing required type parameter or spurious type parameter must fail.
    try std.testing.expectEqual(@as(?SplitMnemonic, null), resolveMnemonic("const"));
    try std.testing.expectEqual(@as(?SplitMnemonic, null), resolveMnemonic("add.i32"));
    try std.testing.expectEqual(@as(?SplitMnemonic, null), resolveMnemonic("unknown.op"));
}
