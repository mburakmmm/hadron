const std = @import("std");

const SchemaOpcode = struct {
    id: u16,
    mnemonic: []const u8,
    zig_name: []const u8,
    family: []const u8,
    syntax: []const u8,
    has_type_param: bool,
    result_count: []const u8,
    is_terminator: bool,
    may_trap: bool,
    has_side_effects: bool,
    capability: []const u8,
};

/// Upper bound on schema ids: `index_by_id` is a dense array of `max_dense_id + 1` u16 slots.
const max_dense_id: u16 = 4096;

const SchemaFile = struct {
    schema_version: []const u8,
    hir_version: []const u8,
    opcodes: []const SchemaOpcode,
};

const valid_families = [_][]const u8{
    "constant",   "int_arith", "bitwise",  "int_cmp", "select", "control",
    "fp_arith",   "fp_cmp",    "fp_class", "conv",    "memory", "call",
    "terminator", "vector",    "atomic",
};

const valid_syntaxes = [_][]const u8{
    "const_lit",     "unop",           "binop",       "ternop",
    "guard",         "addr",           "stackalloc",  "fieldaddr",
    "load",          "store",          "shuffle",     "vload_masked",
    "vstore_masked", "gather",         "scatter",     "call",
    "call_indirect", "jump",           "branch",      "switch_term",
    "ret",           "trap",           "atomic_load", "atomic_store",
    "atomic_rmw",    "atomic_cmpxchg", "fence",
};

const valid_results = [_][]const u8{ "zero", "one", "two", "variadic" };
const valid_capabilities = [_][]const u8{ "core", "simd", "atomics" };

fn containsStr(haystack: []const []const u8, needle: []const u8) bool {
    for (haystack) |item| {
        if (std.mem.eql(u8, item, needle)) return true;
    }
    return false;
}

fn isValidZigIdent(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name, 0..) |c, i| {
        if (i == 0) {
            if (!std.ascii.isAlphabetic(c) and c != '_') return false;
        } else {
            if (!std.ascii.isAlphanumeric(c) and c != '_') return false;
        }
    }
    return true;
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 3) {
        std.debug.print("usage: gen_opcodes <schema.json> <output.zig>\n", .{});
        return error.InvalidArguments;
    }

    const input_path = args[1];
    const output_path = args[2];
    const io = init.io;

    const json_bytes = try std.Io.Dir.cwd().readFileAlloc(io, input_path, arena, .limited(4 * 1024 * 1024));
    const parsed = try std.json.parseFromSlice(SchemaFile, arena, json_bytes, .{});
    const schema = parsed.value;

    if (schema.opcodes.len == 0) return error.EmptySchema;
    // Table indices must fit in u16 and stay distinct from the `no_entry` sentinel.
    if (schema.opcodes.len >= std.math.maxInt(u16)) return error.TooManyOpcodes;

    var seen_ids: std.AutoHashMapUnmanaged(u16, void) = .empty;
    var seen_mnemonics: std.StringHashMapUnmanaged(void) = .empty;
    var seen_names: std.StringHashMapUnmanaged(void) = .empty;

    for (schema.opcodes) |op| {
        if (op.id == 0) return error.InvalidOpcodeId;
        if ((try seen_ids.getOrPut(arena, op.id)).found_existing) return error.DuplicateOpcodeId;
        if (op.mnemonic.len == 0) return error.EmptyMnemonic;
        if ((try seen_mnemonics.getOrPut(arena, op.mnemonic)).found_existing) return error.DuplicateMnemonic;
        if (!isValidZigIdent(op.zig_name)) return error.InvalidZigIdent;
        if ((try seen_names.getOrPut(arena, op.zig_name)).found_existing) return error.DuplicateZigName;
        if (!containsStr(&valid_families, op.family)) return error.InvalidFamily;
        if (!containsStr(&valid_syntaxes, op.syntax)) return error.InvalidSyntax;
        if (!containsStr(&valid_results, op.result_count)) return error.InvalidResultCount;
        if (!containsStr(&valid_capabilities, op.capability)) return error.InvalidCapability;
    }

    var out: std.Io.Writer.Allocating = .init(arena);
    const w = &out.writer;

    try w.writeAll(
        \\// Generated deterministically from schemas/hir_opcodes.json by tools/gen_opcodes.zig.
        \\// Do not edit manually.
        \\const std = @import("std");
        \\
        \\pub const schema_version: []const u8 = "
    );
    try w.writeAll(schema.schema_version);
    try w.writeAll(
        \\";
        \\pub const hir_version: []const u8 = "
    );
    try w.writeAll(schema.hir_version);
    try w.writeAll(
        \\";
        \\
        \\pub const Family = enum {
        \\    constant,
        \\    int_arith,
        \\    bitwise,
        \\    int_cmp,
        \\    select,
        \\    control,
        \\    fp_arith,
        \\    fp_cmp,
        \\    fp_class,
        \\    conv,
        \\    memory,
        \\    call,
        \\    terminator,
        \\    vector,
        \\    atomic,
        \\};
        \\
        \\pub const SyntaxKind = enum {
        \\    const_lit,
        \\    unop,
        \\    binop,
        \\    ternop,
        \\    guard,
        \\    addr,
        \\    stackalloc,
        \\    fieldaddr,
        \\    load,
        \\    store,
        \\    shuffle,
        \\    vload_masked,
        \\    vstore_masked,
        \\    gather,
        \\    scatter,
        \\    call,
        \\    call_indirect,
        \\    jump,
        \\    branch,
        \\    switch_term,
        \\    ret,
        \\    trap,
        \\    atomic_load,
        \\    atomic_store,
        \\    atomic_rmw,
        \\    atomic_cmpxchg,
        \\    fence,
        \\};
        \\
        \\pub const ResultCount = enum {
        \\    zero,
        \\    one,
        \\    two,
        \\    variadic,
        \\};
        \\
        \\pub const Capability = enum {
        \\    core,
        \\    simd,
        \\    atomics,
        \\};
        \\
        \\pub const Opcode = enum(u16) {
        \\
    );

    for (schema.opcodes) |op| {
        try w.print("    {s} = {d},\n", .{ op.zig_name, op.id });
    }

    try w.writeAll(
        \\};
        \\
        \\pub const OpcodeInfo = struct {
        \\    op: Opcode,
        \\    id: u16,
        \\    mnemonic: []const u8,
        \\    family: Family,
        \\    syntax: SyntaxKind,
        \\    has_type_param: bool,
        \\    result_count: ResultCount,
        \\    is_terminator: bool,
        \\    may_trap: bool,
        \\    has_side_effects: bool,
        \\    capability: Capability,
        \\};
        \\
        \\pub const table = [_]OpcodeInfo{
        \\
    );

    for (schema.opcodes) |op| {
        try w.print(
            \\    .{{
            \\        .op = .{s},
            \\        .id = {d},
            \\        .mnemonic = "{s}",
            \\        .family = .{s},
            \\        .syntax = .{s},
            \\        .has_type_param = {},
            \\        .result_count = .{s},
            \\        .is_terminator = {},
            \\        .may_trap = {},
            \\        .has_side_effects = {},
            \\        .capability = .{s},
            \\    }},
            \\
        ,
            .{
                op.zig_name,
                op.id,
                op.mnemonic,
                op.family,
                op.syntax,
                op.has_type_param,
                op.result_count,
                op.is_terminator,
                op.may_trap,
                op.has_side_effects,
                op.capability,
            },
        );
    }

    try w.writeAll(
        \\};
        \\
        \\const lookup_map = std.StaticStringMap(Opcode).initComptime(.{
        \\
    );

    for (schema.opcodes) |op| {
        try w.print("    .{{ \"{s}\", .{s} }},\n", .{ op.mnemonic, op.zig_name });
    }

    try w.writeAll(
        \\});
        \\
        \\pub fn lookup(mnemonic: []const u8) ?Opcode {
        \\    return lookup_map.get(mnemonic);
        \\}
        \\
        \\/// Dense id -> `table` index map (M05P/P5.1): O(1) `fromId`/`info` instead of a linear scan.
        \\/// `no_entry` marks ids that name no opcode.
        \\const no_entry = std.math.maxInt(u16);
        \\const index_by_id = [_]u16{
        \\
    );

    // Ids are unique and non-zero (validated above) but need not be contiguous or in table order.
    var max_id: u16 = 0;
    for (schema.opcodes) |op| max_id = @max(max_id, op.id);
    if (max_id > max_dense_id) return error.OpcodeIdTooLarge;
    {
        const slots = try arena.alloc(u16, @as(usize, max_id) + 1);
        @memset(slots, std.math.maxInt(u16));
        for (schema.opcodes, 0..) |op, idx| slots[op.id] = @intCast(idx);
        for (slots, 0..) |s, i| {
            if (s == std.math.maxInt(u16)) {
                try w.writeAll("    no_entry,\n");
            } else {
                try w.print("    {d}, // id {d}\n", .{ s, i });
            }
        }
    }

    try w.writeAll(
        \\};
        \\
        \\pub fn fromId(raw_id: u16) ?Opcode {
        \\    if (raw_id >= index_by_id.len) return null;
        \\    const idx = index_by_id[raw_id];
        \\    if (idx == no_entry) return null;
        \\    return table[idx].op;
        \\}
        \\
        \\pub fn info(op: Opcode) *const OpcodeInfo {
        \\    // Every enum value is a schema id, so the slot is always populated.
        \\    return &table[index_by_id[@intFromEnum(op)]];
        \\}
        \\
    );

    try std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = output_path,
        .data = out.written(),
    });
}
