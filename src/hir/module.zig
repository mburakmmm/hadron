const std = @import("std");
const ids = @import("../core/ids.zig");
const limits_mod = @import("../core/limits.zig");
const arena_mod = @import("../core/arena.zig");
const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const target_mod = @import("../target/target.zig");
const types = @import("types.zig");
const opcodes = @import("opcodes.zig");

pub const ModuleError = limits_mod.LimitError || types.TypeError || error{
    InvalidFunction,
    InvalidBlock,
    InvalidValue,
    EntryBlockParamNotAllowed,
};

pub const ValueDef = union(enum) {
    func_param: u32,
    block_param: struct {
        block: ids.BlockId,
        index: u32,
    },
    inst_result: struct {
        inst: ids.InstId,
        index: u32,
    },
};

pub const Value = struct {
    ty: ids.TypeId,
    def: ValueDef,
};

pub const Literal = union(enum) {
    /// 4-byte alignment keeps `Operand`, the largest pool of a module, at 24 instead of 48 bytes.
    int: i128 align(4),
    boolean: bool,
    float_f64: f64 align(4),
    float_bits: struct {
        ty: ids.TypeId,
        bits: u64 align(4),
    },
    null_ptr,
};

pub const Operand = union(enum) {
    value: ids.ValueId,
    literal: Literal,

    comptime {
        std.debug.assert(@sizeOf(Operand) == 24);
    }
};

pub const Edge = struct {
    target: ids.BlockId,
    args: ids.IndexSpan = .empty,
};

pub const SwitchCase = struct {
    value: Literal,
    edge: Edge,
};

pub const MemAttrs = struct {
    align_bytes: ?u32 = null,
    is_volatile: bool = false,
    /// Only between the loop vectorizer and `opt/cond_store.zig`: a store of `select c, a, b` that
    /// must leave the lanes alone which take the first (or second) value.
    kept: enum(u8) { none, first, second } = .none,
};

pub const AtomicOrder = enum(u8) {
    relaxed,
    acquire,
    release,
    acq_rel,
    seq_cst,
};

pub const AtomicScope = enum(u8) {
    system,
    workgroup,
    device,
    subgroup,
};

pub const AtomicAttrs = struct {
    order: AtomicOrder = .seq_cst,
    failure_order: ?AtomicOrder = null,
    scope: AtomicScope = .system,
    align_bytes: ?u32 = null,
};

pub const SymbolAttrs = struct {
    cc: ?types.CallingConv = null,
    is_export: bool = false,
    is_readonly: bool = false,
    /// Every thread has its own instance.
    is_tls: bool = false,
    align_bytes: ?u32 = null,
};

pub const InstExtra = union(enum) {
    none,
    symbol: ids.SymbolId,
    field_index: u32,
    trap_code: ids.SymbolId,
    mem_attrs: MemAttrs,
    atomic_attrs: AtomicAttrs,
    shuffle_mask: ids.IndexSpan,
    jump: Edge,
    branch: struct {
        then_edge: Edge,
        else_edge: Edge,
    },
    switch_data: struct {
        default_edge: Edge,
        cases: ids.IndexSpan,
    },
};

pub const Inst = struct {
    opcode: u16,
    ty: ids.TypeId,
    block: ids.BlockId,
    operands: ids.IndexSpan,
    results: ids.IndexSpan,
    uses_rich_operands: bool = false,
    alive: bool = true,
};

pub const Block = struct {
    params: std.ArrayList(ids.ValueId) = .empty,
    insts: std.ArrayList(ids.InstId) = .empty,
    alive: bool = true,

    pub fn deinit(self: *Block, allocator: std.mem.Allocator) void {
        self.params.deinit(allocator);
        self.insts.deinit(allocator);
    }
};

pub const TypeAlias = struct {
    name: ids.SymbolId,
    ty: ids.TypeId,
    span: diag.SourceSpan = .{},
};

/// `addr(@symbol, offset)`: the address `offset` bytes behind the start of a symbol.
pub const SymbolOffset = struct { sym: ids.SymbolId, offset: i32 = 0 };

pub const GlobalInit = union(enum) {
    zero,
    scalar: Literal,
    addr_sym: SymbolOffset,
    aggregate: struct {
        elements: ids.IndexSpan,
        is_struct: bool,
    },
};

pub const Global = struct {
    name: ids.SymbolId,
    ty: ids.TypeId,
    attrs: SymbolAttrs = .{},
    is_extern: bool = false,
    init: ?GlobalInit = null,
    span: diag.SourceSpan = .{},
};

/// `file N "name"`: a source file that `loc` refers to by its number.
/// `diag.SourceSpan` without the location, which few modules have.
pub const TextSpan = struct { start: u32 = 0, end: u32 = 0, line: u32 = 1, col: u32 = 1 };

pub const SourceFile = struct { number: u32, name: []const u8 };

/// `loc(file, line, column)`: where the front end found an instruction or a function. Column 0 is unknown.
pub const Loc = struct {
    file: u32,
    line: u32,
    col: u32,

    pub const max_line = 0xff_ffff;
    pub const max_col = 0xffff;
};

/// Function-scoped IR storage supporting dense IDs and non-monotonic edits.
pub const Function = struct {
    name: ids.SymbolId,
    cc: types.CallingConv,
    is_declaration: bool,
    /// `...` after the parameters (declarations with the C convention only).
    variadic: bool = false,
    attrs: SymbolAttrs = .{},
    /// Set by `opt/nan_version.zig` where switching the hardware to canonical NaNs pays. A hint for
    /// the selector; not part of the text or of any result.
    default_nan: bool = false,
    span: diag.SourceSpan = .{},
    /// Where the function starts in the program text, as `SourceSpan.loc`.
    loc: u32 = 0,
    /// For the instructions that the C API appends next.
    next_loc: u32 = 0,
    /// While a pass rewrites: the location of new instructions that come without one (`workFor`).
    work_loc: u32 = 0,
    params: std.ArrayList(ids.ValueId) = .empty,
    param_exts: std.ArrayList(types.AbiExt) = .empty,
    result_types: std.ArrayList(ids.TypeId) = .empty,
    result_exts: std.ArrayList(types.AbiExt) = .empty,
    blocks: std.ArrayList(Block) = .empty,
    block_order: std.ArrayList(ids.BlockId) = .empty,
    block_names: std.ArrayList(ids.SymbolId) = .empty,
    insts: std.ArrayList(Inst) = .empty,
    /// Read with `spanOf`.
    inst_spans: std.ArrayList(TextSpan) = .empty,
    /// Their `SourceSpan.loc`, up to the last instruction that has one.
    inst_locs: std.ArrayList(u32) = .empty,
    inst_extras: std.ArrayList(InstExtra) = .empty,
    values: std.ArrayList(Value) = .empty,
    value_names: std.ArrayList(ids.SymbolId) = .empty,
    operand_pool: std.ArrayList(ids.ValueId) = .empty,
    rich_operand_pool: std.ArrayList(Operand) = .empty,
    result_pool: std.ArrayList(ids.ValueId) = .empty,
    edge_arg_pool: std.ArrayList(Operand) = .empty,
    switch_cases: std.ArrayList(SwitchCase) = .empty,
    shuffle_indices: std.ArrayList(u32) = .empty,
    limit_hit: ?limits_mod.Limit = null,

    fn limited(self: *Function, limit: limits_mod.Limit) limits_mod.LimitError {
        self.limit_hit = limit;
        return error.ResourceLimitExceeded;
    }

    pub fn init(
        allocator: std.mem.Allocator,
        name: ids.SymbolId,
        param_types: []const ids.TypeId,
        result_types: []const ids.TypeId,
        cc: types.CallingConv,
        is_declaration: bool,
        type_pool: *const types.TypePool,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!Function {
        // `Module.createFunction` names the limit.
        if (param_types.len > limits.max_aggregate_fields or result_types.len > limits.max_aggregate_fields) {
            return error.ResourceLimitExceeded;
        }
        if (param_types.len > @as(usize, limits.max_values_per_func)) {
            return error.ResourceLimitExceeded;
        }
        for (param_types) |pt| {
            if (!type_pool.isValueType(pt)) return error.InvalidType;
        }
        for (result_types) |rt| {
            if (!type_pool.isValueType(rt)) return error.InvalidType;
        }

        var func: Function = .{
            .name = name,
            .cc = cc,
            .is_declaration = is_declaration,
        };
        errdefer func.deinit(allocator);

        // Signature lists never grow: exact capacity.
        try func.result_types.ensureTotalCapacityPrecise(allocator, result_types.len);
        func.result_types.appendSliceAssumeCapacity(result_types);
        try func.result_exts.ensureTotalCapacityPrecise(allocator, result_types.len);
        func.result_exts.appendNTimesAssumeCapacity(.none, result_types.len);
        try func.param_exts.ensureTotalCapacityPrecise(allocator, param_types.len);
        func.param_exts.appendNTimesAssumeCapacity(.none, param_types.len);
        try func.params.ensureTotalCapacityPrecise(allocator, param_types.len);
        try func.values.ensureUnusedCapacity(allocator, param_types.len);
        try func.value_names.ensureUnusedCapacity(allocator, param_types.len);

        for (param_types, 0..) |pt, idx| {
            const val_id = try ids.ValueId.fromIndex(func.values.items.len);
            func.values.appendAssumeCapacity(.{
                .ty = pt,
                .def = .{ .func_param = @intCast(idx) },
            });
            func.value_names.appendAssumeCapacity(.invalid);
            func.params.appendAssumeCapacity(val_id);
        }

        return func;
    }

    /// A copy with the same ids that shares no memory with this function.
    pub fn clone(self: *const Function, allocator: std.mem.Allocator) error{OutOfMemory}!Function {
        var c: Function = .{ .name = self.name, .cc = self.cc, .is_declaration = self.is_declaration };
        errdefer c.deinit(allocator);
        inline for (@typeInfo(Function).@"struct".field_names) |name| {
            if (comptime std.mem.eql(u8, name, "blocks")) continue;
            const from = &@field(self, name);
            if (comptime isList(@TypeOf(from.*))) {
                @field(c, name) = try from.clone(allocator);
            } else @field(c, name) = from.*;
        }
        try c.blocks.ensureTotalCapacityPrecise(allocator, self.blocks.items.len);
        for (self.blocks.items) |b| {
            var params = try b.params.clone(allocator);
            errdefer params.deinit(allocator);
            const insts = try b.insts.clone(allocator);
            var nb = b;
            nb.params = params;
            nb.insts = insts;
            c.blocks.appendAssumeCapacity(nb);
        }
        return c;
    }

    fn isList(comptime T: type) bool {
        return @typeInfo(T) == .@"struct" and @hasField(T, "items");
    }

    pub fn deinit(self: *Function, allocator: std.mem.Allocator) void {
        for (self.blocks.items) |*blk| {
            blk.deinit(allocator);
        }
        self.params.deinit(allocator);
        self.param_exts.deinit(allocator);
        self.result_types.deinit(allocator);
        self.result_exts.deinit(allocator);
        self.blocks.deinit(allocator);
        self.block_order.deinit(allocator);
        self.block_names.deinit(allocator);
        self.insts.deinit(allocator);
        self.inst_spans.deinit(allocator);
        self.inst_locs.deinit(allocator);
        self.inst_extras.deinit(allocator);
        self.values.deinit(allocator);
        self.value_names.deinit(allocator);
        self.operand_pool.deinit(allocator);
        self.rich_operand_pool.deinit(allocator);
        self.result_pool.deinit(allocator);
        self.edge_arg_pool.deinit(allocator);
        self.switch_cases.deinit(allocator);
        self.shuffle_indices.deinit(allocator);
    }

    /// Frees everything but the name and the attributes. For a function about to be removed.
    pub fn dropBody(self: *Function, allocator: std.mem.Allocator) void {
        const left: Function = .{ .name = self.name, .cc = self.cc, .is_declaration = self.is_declaration, .variadic = self.variadic, .attrs = self.attrs, .span = self.span };
        self.deinit(allocator);
        self.* = left;
    }

    /// Returns the growth slack of the instruction-level pools once a pass is done with the function.
    pub fn trimSlack(self: *Function, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        inline for (comptime std.meta.fieldNames(FunctionBuffers.Lists)) |name| try trimList(&@field(self, name), allocator);
        for (self.blocks.items) |*blk| {
            try trimList(&blk.params, allocator);
            try trimList(&blk.insts, allocator);
        }
    }

    /// Rebuilds the operand and edge-argument pools from the live instructions. Passes append new
    /// lists and leave the old ones behind; the module keeps every pool until code generation ends.
    pub fn compactPools(self: *Function, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        var n_ops: usize = 0;
        var n_rich: usize = 0;
        var n_args: usize = 0;
        for (self.insts.items, 0..) |inst, i| {
            if (!inst.alive) continue;
            if (inst.uses_rich_operands) n_rich += inst.operands.len else n_ops += inst.operands.len;
            switch (self.inst_extras.items[i]) {
                .jump => |e| n_args += e.args.len,
                .branch => |br| n_args += br.then_edge.args.len + br.else_edge.args.len,
                .switch_data => return, // case tables point into the pool as well; rare, left alone
                else => {},
            }
        }
        if (n_ops == self.operand_pool.items.len and n_rich == self.rich_operand_pool.items.len and n_args == self.edge_arg_pool.items.len) return;

        var ops: std.ArrayList(ids.ValueId) = .empty;
        errdefer ops.deinit(allocator);
        try ops.ensureTotalCapacityPrecise(allocator, n_ops);
        var rich: std.ArrayList(Operand) = .empty;
        errdefer rich.deinit(allocator);
        try rich.ensureTotalCapacityPrecise(allocator, n_rich);
        var args: std.ArrayList(Operand) = .empty;
        errdefer args.deinit(allocator);
        try args.ensureTotalCapacityPrecise(allocator, n_args);
        for (self.insts.items, 0..) |*inst, i| {
            const old = inst.operands;
            if (!inst.alive) {
                inst.operands = .empty;
                self.inst_extras.items[i] = .none;
                continue;
            }
            if (inst.uses_rich_operands) {
                inst.operands.start = @intCast(rich.items.len);
                rich.appendSliceAssumeCapacity(self.rich_operand_pool.items[old.start..][0..old.len]);
            } else {
                inst.operands.start = @intCast(ops.items.len);
                ops.appendSliceAssumeCapacity(self.operand_pool.items[old.start..][0..old.len]);
            }
            switch (self.inst_extras.items[i]) {
                .jump => |*e| self.moveArgs(e, &args),
                .branch => |*br| {
                    self.moveArgs(&br.then_edge, &args);
                    self.moveArgs(&br.else_edge, &args);
                },
                else => {},
            }
        }
        self.operand_pool.deinit(allocator);
        self.operand_pool = ops;
        self.rich_operand_pool.deinit(allocator);
        self.rich_operand_pool = rich;
        self.edge_arg_pool.deinit(allocator);
        self.edge_arg_pool = args;
    }

    /// P6.S1: also drops the dead instructions and the values nothing defines any more. Both are
    /// renumbered in their old order, so ids from before the call are invalid afterwards.
    pub fn compact(self: *Function, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        try self.compactPools(allocator);
        var live: usize = 0;
        for (self.insts.items) |inst| live += @intFromBool(inst.alive);
        // Not worth the walk for a few.
        if ((self.insts.items.len - live) * 16 <= self.insts.items.len) return;

        const none = std.math.maxInt(u32);
        const maps = try allocator.alloc(u32, self.insts.items.len + self.values.items.len);
        defer allocator.free(maps);
        @memset(maps, none);
        const inst_map = maps[0..self.insts.items.len];
        const value_map = maps[self.insts.items.len..];
        for (self.params.items) |v| value_map[v.toIndex().?] = 0;
        for (self.blocks.items) |blk| for (blk.params.items) |v| {
            value_map[v.toIndex().?] = 0;
        };
        var n_results: usize = 0;
        for (self.insts.items) |inst| if (inst.alive) {
            for (inst.results.slice(ids.ValueId, self.result_pool.items)) |v| value_map[v.toIndex().?] = 0;
            n_results += inst.results.len;
        };
        var next: u32 = 0;
        for (value_map) |*m| if (m.* != none) {
            m.* = next;
            next += 1;
        };
        const n_values = next;
        next = 0;
        for (self.insts.items, inst_map) |inst, *m| if (inst.alive) {
            m.* = next;
            next += 1;
        };

        // Nothing changes when something kept still names something dropped.
        for (self.insts.items, self.inst_extras.items) |inst, extra| if (inst.alive) {
            const known = if (inst.uses_rich_operands) knownOperands(value_map, inst.operands.slice(Operand, self.rich_operand_pool.items)) else for (inst.operands.slice(ids.ValueId, self.operand_pool.items)) |v| {
                if (value_map[v.toIndex().?] == none) break false;
            } else true;
            if (!known) return;
            switch (extra) {
                .jump => |e| if (!knownOperands(value_map, e.args.slice(Operand, self.edge_arg_pool.items))) return,
                .branch => |br| for ([_]Edge{ br.then_edge, br.else_edge }) |e| {
                    if (!knownOperands(value_map, e.args.slice(Operand, self.edge_arg_pool.items))) return;
                },
                .switch_data => return, // see `compactPools`
                else => {},
            }
        };
        var results: std.ArrayList(ids.ValueId) = .empty;
        errdefer results.deinit(allocator);
        try results.ensureTotalCapacityPrecise(allocator, n_results);

        // From here on nothing fails. Every element moves to the front or stays.
        for (self.insts.items, 0..) |inst, i| if (inst.alive) {
            const to = inst_map[i];
            const start: u32 = @intCast(results.items.len);
            for (inst.results.slice(ids.ValueId, self.result_pool.items)) |v| results.appendAssumeCapacity(@fromBackingInt(value_map[v.toIndex().?]));
            self.insts.items[to] = inst;
            self.insts.items[to].results.start = start;
            self.inst_extras.items[to] = self.inst_extras.items[i];
            self.inst_spans.items[to] = self.inst_spans.items[i];
            if (i < self.inst_locs.items.len) self.inst_locs.items[to] = self.inst_locs.items[i];
        };
        self.result_pool.deinit(allocator);
        self.result_pool = results;
        for (value_map, 0..) |to, i| if (to != none) {
            var v = self.values.items[i];
            if (v.def == .inst_result) v.def.inst_result.inst = @fromBackingInt(inst_map[v.def.inst_result.inst.toIndex().?]);
            self.values.items[to] = v;
            self.value_names.items[to] = self.value_names.items[i];
        };
        self.insts.shrinkRetainingCapacity(live);
        self.inst_extras.shrinkRetainingCapacity(live);
        self.inst_spans.shrinkRetainingCapacity(live);
        self.inst_locs.shrinkRetainingCapacity(@min(live, self.inst_locs.items.len));
        self.values.shrinkRetainingCapacity(n_values);
        self.value_names.shrinkRetainingCapacity(n_values);
        for (self.operand_pool.items) |*v| v.* = @fromBackingInt(value_map[v.toIndex().?]);
        for ([_][]Operand{ self.rich_operand_pool.items, self.edge_arg_pool.items }) |pool| for (pool) |*o| {
            if (o.* == .value) o.value = @fromBackingInt(value_map[o.value.toIndex().?]);
        };
        for (self.params.items) |*v| v.* = @fromBackingInt(value_map[v.toIndex().?]);
        for (self.blocks.items) |*blk| {
            for (blk.params.items) |*v| v.* = @fromBackingInt(value_map[v.toIndex().?]);
            var n: usize = 0;
            for (blk.insts.items) |iid| if (inst_map[iid.toIndex().?] != none) {
                blk.insts.items[n] = @fromBackingInt(inst_map[iid.toIndex().?]);
                n += 1;
            };
            blk.insts.shrinkRetainingCapacity(n);
        }
        try self.trimSlack(allocator);
    }

    fn knownOperands(value_map: []const u32, ops: []const Operand) bool {
        for (ops) |o| if (o == .value and value_map[o.value.toIndex().?] == std.math.maxInt(u32)) return false;
        return true;
    }

    fn moveArgs(self: *const Function, edge: *Edge, to: *std.ArrayList(Operand)) void {
        const old = edge.args;
        edge.args.start = @intCast(to.items.len);
        to.appendSliceAssumeCapacity(self.edge_arg_pool.items[old.start..][0..old.len]);
    }

    /// Whether any list `trimSlack` covers holds unused capacity.
    pub fn hasSlack(self: *const Function) bool {
        inline for (comptime std.meta.fieldNames(FunctionBuffers.Lists)) |name| {
            if (@field(self, name).capacity != @field(self, name).items.len) return true;
        }
        for (self.blocks.items) |*blk| {
            if (blk.params.capacity != blk.params.items.len or blk.insts.capacity != blk.insts.items.len) return true;
        }
        return false;
    }

    pub fn paramExt(self: *const Function, idx: usize) types.AbiExt {
        return types.extAtSlice(self.param_exts.items, idx);
    }

    pub fn resultExt(self: *const Function, idx: usize) types.AbiExt {
        return types.extAtSlice(self.result_exts.items, idx);
    }

    pub fn setParamExt(self: *Function, idx: usize, ext: types.AbiExt) void {
        if (idx < self.param_exts.items.len) self.param_exts.items[idx] = ext;
    }

    pub fn setResultExt(self: *Function, idx: usize, ext: types.AbiExt) void {
        if (idx < self.result_exts.items.len) self.result_exts.items[idx] = ext;
    }

    pub fn createBlock(
        self: *Function,
        allocator: std.mem.Allocator,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!ids.BlockId {
        return self.createNamedBlock(allocator, .invalid, limits);
    }

    pub fn createNamedBlock(
        self: *Function,
        allocator: std.mem.Allocator,
        name: ids.SymbolId,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!ids.BlockId {
        if (self.blocks.items.len >= limits.max_blocks_per_func) return self.limited(.max_blocks_per_func);
        const block_id = try ids.BlockId.fromIndex(self.blocks.items.len);

        try self.blocks.ensureUnusedCapacity(allocator, 1);
        try self.block_order.ensureUnusedCapacity(allocator, 1);
        try self.block_names.ensureUnusedCapacity(allocator, 1);

        self.blocks.appendAssumeCapacity(.{});
        self.block_order.appendAssumeCapacity(block_id);
        self.block_names.appendAssumeCapacity(name);
        return block_id;
    }

    pub fn addBlockParam(
        self: *Function,
        allocator: std.mem.Allocator,
        block_id: ids.BlockId,
        ty: ids.TypeId,
        type_pool: *const types.TypePool,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!ids.ValueId {
        return self.addNamedBlockParam(allocator, block_id, .invalid, ty, type_pool, limits);
    }

    pub fn addNamedBlockParam(
        self: *Function,
        allocator: std.mem.Allocator,
        block_id: ids.BlockId,
        name: ids.SymbolId,
        ty: ids.TypeId,
        type_pool: *const types.TypePool,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!ids.ValueId {
        const block_idx = block_id.toIndex() orelse return error.InvalidBlock;
        if (block_idx >= self.blocks.items.len or !self.blocks.items[block_idx].alive) {
            return error.InvalidBlock;
        }
        if (block_idx == 0) return error.EntryBlockParamNotAllowed;
        if (!type_pool.isValueType(ty)) return error.InvalidType;

        if (self.values.items.len >= limits.max_values_per_func) return self.limited(.max_values_per_func);
        const val_id = try ids.ValueId.fromIndex(self.values.items.len);

        try self.values.ensureUnusedCapacity(allocator, 1);
        try self.value_names.ensureUnusedCapacity(allocator, 1);
        try self.blocks.items[block_idx].params.ensureUnusedCapacity(allocator, 1);

        const param_index: u32 = @intCast(self.blocks.items[block_idx].params.items.len);
        self.values.appendAssumeCapacity(.{
            .ty = ty,
            .def = .{ .block_param = .{ .block = block_id, .index = param_index } },
        });
        self.value_names.appendAssumeCapacity(name);
        self.blocks.items[block_idx].params.appendAssumeCapacity(val_id);
        return val_id;
    }

    /// The instruction behind `iid` in its block.
    pub fn instAfter(self: *const Function, iid: ids.InstId) ?ids.InstId {
        const list = self.blocks.items[self.insts.items[iid.toIndex().?].block.toIndex().?].insts.items;
        const at = std.mem.findScalarLast(ids.InstId, list, iid) orelse return null;
        for (list[at + 1 ..]) |next| if (self.insts.items[next.toIndex().?].alive) return next;
        return null;
    }

    /// Whether `term` returns exactly `vals`, itself or through a jump to a block that only returns.
    pub fn returnsValues(self: *const Function, term: ids.InstId, vals: []const ids.ValueId) bool {
        const op = opcodes.fromId(self.insts.items[term.toIndex().?].opcode) orelse return false;
        if (op == .ret) {
            if (self.operandCount(term) != vals.len) return false;
            for (vals, 0..) |v, k| if (!isValue(self.operandAt(term, k), v)) return false;
            return true;
        }
        if (op != .jump) return false;
        const edge = self.instExtra(term).?.jump;
        const target = &self.blocks.items[edge.target.toIndex().?];
        const ret = for (target.insts.items) |iid| {
            if (self.insts.items[iid.toIndex().?].alive) break iid;
        } else return false;
        if (opcodes.fromId(self.insts.items[ret.toIndex().?].opcode) != .ret or self.operandCount(ret) != vals.len) return false;
        const args = edge.args.slice(Operand, self.edge_arg_pool.items);
        for (vals, 0..) |v, k| {
            const r = self.operandAt(ret, k);
            if (r != .value) return false;
            const pi = for (target.params.items, 0..) |p, i| {
                if (ids.ValueId.eql(p, r.value)) break i;
            } else return false;
            if (!isValue(args[pi], v)) return false;
        }
        return true;
    }

    /// Whether the call `iid` is a `tailcall` that nothing has come behind.
    pub fn tailReturns(self: *const Function, iid: ids.InstId) bool {
        const next = self.instAfter(iid) orelse return false;
        return self.returnsValues(next, self.instResults(iid) orelse &.{});
    }

    fn operandCount(self: *const Function, iid: ids.InstId) usize {
        if (self.instRichOperands(iid)) |r| return r.len;
        return if (self.instOperands(iid)) |o| o.len else 0;
    }

    fn operandAt(self: *const Function, iid: ids.InstId, k: usize) Operand {
        if (self.instRichOperands(iid)) |r| return r[k];
        return .{ .value = self.instOperands(iid).?[k] };
    }

    fn isValue(o: Operand, v: ids.ValueId) bool {
        return o == .value and ids.ValueId.eql(o.value, v);
    }

    pub fn setFuncParamName(self: *Function, param_idx: usize, name: ids.SymbolId) void {
        const val_id = self.params.items[param_idx];
        self.value_names.items[val_id.toIndex().?] = name;
    }

    pub fn appendInst(
        self: *Function,
        allocator: std.mem.Allocator,
        block_id: ids.BlockId,
        opcode: u16,
        ty: ids.TypeId,
        operands: []const ids.ValueId,
        result_types: []const ids.TypeId,
        type_pool: *const types.TypePool,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!ids.InstId {
        const block_idx = block_id.toIndex() orelse return error.InvalidBlock;
        if (block_idx >= self.blocks.items.len or !self.blocks.items[block_idx].alive) {
            return error.InvalidBlock;
        }
        if (type_pool.get(ty) == null) return error.InvalidType;

        for (operands) |op| {
            const op_idx = op.toIndex() orelse return error.InvalidValue;
            if (op_idx >= self.values.items.len) return error.InvalidValue;
        }
        for (result_types) |rt| {
            if (!type_pool.isValueType(rt)) return error.InvalidType;
        }

        if (self.insts.items.len >= limits.max_insts_per_func) return self.limited(.max_insts_per_func);
        const inst_id = try ids.InstId.fromIndex(self.insts.items.len);

        const next_val_count = self.values.items.len + result_types.len;
        if (next_val_count > limits.max_values_per_func) return self.limited(.max_values_per_func);
        if (next_val_count > ids.ValueId.invalid_raw) return error.IdOverflow;

        if (self.operand_pool.items.len + operands.len > std.math.maxInt(u32)) return error.IdOverflow;
        if (self.result_pool.items.len + result_types.len > std.math.maxInt(u32)) return error.IdOverflow;

        try self.insts.ensureUnusedCapacity(allocator, 1);
        try self.inst_spans.ensureUnusedCapacity(allocator, 1);
        try self.inst_extras.ensureUnusedCapacity(allocator, 1);
        try self.blocks.items[block_idx].insts.ensureUnusedCapacity(allocator, 1);
        try self.operand_pool.ensureUnusedCapacity(allocator, operands.len);
        try self.result_pool.ensureUnusedCapacity(allocator, result_types.len);
        try self.values.ensureUnusedCapacity(allocator, result_types.len);
        try self.value_names.ensureUnusedCapacity(allocator, result_types.len);

        const op_start: u32 = @intCast(self.operand_pool.items.len);
        self.operand_pool.appendSliceAssumeCapacity(operands);

        const res_start: u32 = @intCast(self.result_pool.items.len);
        for (result_types, 0..) |rt, idx| {
            const val_id = ids.ValueId.fromIndex(self.values.items.len) catch unreachable;
            self.values.appendAssumeCapacity(.{
                .ty = rt,
                .def = .{ .inst_result = .{ .inst = inst_id, .index = @intCast(idx) } },
            });
            self.value_names.appendAssumeCapacity(.invalid);
            self.result_pool.appendAssumeCapacity(val_id);
        }

        self.insts.appendAssumeCapacity(.{
            .opcode = opcode,
            .ty = ty,
            .block = block_id,
            .operands = .{ .start = op_start, .len = @intCast(operands.len) },
            .results = .{ .start = res_start, .len = @intCast(result_types.len) },
            .uses_rich_operands = false,
            .alive = true,
        });
        self.inst_spans.appendAssumeCapacity(.{});
        self.inst_extras.appendAssumeCapacity(.none);
        self.blocks.items[block_idx].insts.appendAssumeCapacity(inst_id);
        return inst_id;
    }

    pub fn spanOf(self: *const Function, iid: ids.InstId) diag.SourceSpan {
        return self.spanAt(iid.toIndex().?);
    }

    pub fn spanAt(self: *const Function, i: usize) diag.SourceSpan {
        const s = self.inst_spans.items[i];
        return .{ .start = s.start, .end = s.end, .line = s.line, .col = s.col, .loc = if (i < self.inst_locs.items.len) self.inst_locs.items[i] else 0 };
    }

    /// Instructions made from now on do the work of `iid`. Goes with `defer func.work_loc = 0`.
    pub fn workFor(self: *Function, iid: ids.InstId) void {
        self.work_loc = self.spanOf(iid).loc;
    }

    pub fn appendRichInst(
        self: *Function,
        allocator: std.mem.Allocator,
        block_id: ids.BlockId,
        opcode: u16,
        ty: ids.TypeId,
        operands: []const Operand,
        result_types: []const ids.TypeId,
        result_names: []const ids.SymbolId,
        extra: InstExtra,
        span: diag.SourceSpan,
        allow_forward_refs: bool,
        type_pool: *const types.TypePool,
        limits: limits_mod.ResourceLimits,
    ) ModuleError!ids.InstId {
        const block_idx = block_id.toIndex() orelse return error.InvalidBlock;
        if (block_idx >= self.blocks.items.len or !self.blocks.items[block_idx].alive) {
            return error.InvalidBlock;
        }
        if (type_pool.get(ty) == null) return error.InvalidType;
        if (result_names.len != 0 and result_names.len != result_types.len) return error.InvalidValue;

        for (operands) |op| {
            switch (op) {
                .value => |v| {
                    if (!v.isValid()) {
                        if (!allow_forward_refs) return error.InvalidValue;
                    } else {
                        const op_idx = v.toIndex().?;
                        if (op_idx >= self.values.items.len) return error.InvalidValue;
                    }
                },
                .literal => {},
            }
        }
        for (result_types) |rt| {
            if (!type_pool.isValueType(rt)) return error.InvalidType;
        }

        if (self.insts.items.len >= limits.max_insts_per_func) return self.limited(.max_insts_per_func);
        const inst_id = try ids.InstId.fromIndex(self.insts.items.len);

        const next_val_count = self.values.items.len + result_types.len;
        if (next_val_count > limits.max_values_per_func) return self.limited(.max_values_per_func);
        if (next_val_count > ids.ValueId.invalid_raw) return error.IdOverflow;

        if (self.rich_operand_pool.items.len + operands.len > std.math.maxInt(u32)) return error.IdOverflow;
        if (self.result_pool.items.len + result_types.len > std.math.maxInt(u32)) return error.IdOverflow;

        try self.insts.ensureUnusedCapacity(allocator, 1);
        const loc = if (span.loc != 0) span.loc else self.work_loc;
        if (loc != 0) try self.inst_locs.ensureTotalCapacity(allocator, self.insts.items.len + 1);
        try self.inst_spans.ensureUnusedCapacity(allocator, 1);
        try self.inst_extras.ensureUnusedCapacity(allocator, 1);
        try self.blocks.items[block_idx].insts.ensureUnusedCapacity(allocator, 1);
        try self.rich_operand_pool.ensureUnusedCapacity(allocator, operands.len);
        try self.result_pool.ensureUnusedCapacity(allocator, result_types.len);
        try self.values.ensureUnusedCapacity(allocator, result_types.len);
        try self.value_names.ensureUnusedCapacity(allocator, result_types.len);

        const op_start: u32 = @intCast(self.rich_operand_pool.items.len);
        self.rich_operand_pool.appendSliceAssumeCapacity(operands);

        const res_start: u32 = @intCast(self.result_pool.items.len);
        for (result_types, 0..) |rt, idx| {
            const val_id = ids.ValueId.fromIndex(self.values.items.len) catch unreachable;
            self.values.appendAssumeCapacity(.{
                .ty = rt,
                .def = .{ .inst_result = .{ .inst = inst_id, .index = @intCast(idx) } },
            });
            const name_id = if (result_names.len > 0) result_names[idx] else .invalid;
            self.value_names.appendAssumeCapacity(name_id);
            self.result_pool.appendAssumeCapacity(val_id);
        }

        self.insts.appendAssumeCapacity(.{
            .opcode = opcode,
            .ty = ty,
            .block = block_id,
            .operands = .{ .start = op_start, .len = @intCast(operands.len) },
            .results = .{ .start = res_start, .len = @intCast(result_types.len) },
            .uses_rich_operands = true,
            .alive = true,
        });
        self.inst_spans.appendAssumeCapacity(.{ .start = span.start, .end = span.end, .line = span.line, .col = span.col });
        if (loc != 0) {
            self.inst_locs.appendNTimesAssumeCapacity(0, self.insts.items.len - 1 - self.inst_locs.items.len);
            self.inst_locs.appendAssumeCapacity(loc);
        }
        self.inst_extras.appendAssumeCapacity(extra);
        self.blocks.items[block_idx].insts.appendAssumeCapacity(inst_id);
        return inst_id;
    }

    pub fn appendEdgeArgs(self: *Function, allocator: std.mem.Allocator, args: []const Operand) error{ IdOverflow, OutOfMemory }!ids.IndexSpan {
        if (args.len == 0) return .empty;
        if (self.edge_arg_pool.items.len + args.len > std.math.maxInt(u32)) return error.IdOverflow;
        const start: u32 = @intCast(self.edge_arg_pool.items.len);
        try self.edge_arg_pool.appendSlice(allocator, args);
        return .{ .start = start, .len = @intCast(args.len) };
    }

    pub fn appendSwitchCases(self: *Function, allocator: std.mem.Allocator, cases: []const SwitchCase) error{ IdOverflow, OutOfMemory }!ids.IndexSpan {
        if (cases.len == 0) return .empty;
        if (self.switch_cases.items.len + cases.len > std.math.maxInt(u32)) return error.IdOverflow;
        const start: u32 = @intCast(self.switch_cases.items.len);
        try self.switch_cases.appendSlice(allocator, cases);
        return .{ .start = start, .len = @intCast(cases.len) };
    }

    pub fn instOperands(self: *const Function, inst_id: ids.InstId) ?[]const ids.ValueId {
        const idx = inst_id.toIndex() orelse return null;
        if (idx >= self.insts.items.len) return null;
        const inst = self.insts.items[idx];
        if (inst.uses_rich_operands) return null;
        return inst.operands.slice(ids.ValueId, self.operand_pool.items);
    }

    pub fn instRichOperands(self: *const Function, inst_id: ids.InstId) ?[]const Operand {
        const idx = inst_id.toIndex() orelse return null;
        if (idx >= self.insts.items.len) return null;
        const inst = self.insts.items[idx];
        if (!inst.uses_rich_operands) return null;
        return inst.operands.slice(Operand, self.rich_operand_pool.items);
    }

    pub fn instExtra(self: *const Function, inst_id: ids.InstId) ?InstExtra {
        const idx = inst_id.toIndex() orelse return null;
        if (idx >= self.inst_extras.items.len) return null;
        return self.inst_extras.items[idx];
    }

    pub fn instResults(self: *const Function, inst_id: ids.InstId) ?[]const ids.ValueId {
        const idx = inst_id.toIndex() orelse return null;
        if (idx >= self.insts.items.len) return null;
        return self.insts.items[idx].results.slice(ids.ValueId, self.result_pool.items);
    }
};

/// List buffers a front end reuses while it builds one function after another. A finished function
/// keeps exact-size copies, so a module carries no growth slack.
pub const FunctionBuffers = struct {
    lists: Lists = .{},
    block_insts: std.ArrayList(ids.InstId) = .empty,

    const Lists = struct {
        blocks: std.ArrayList(Block) = .empty,
        block_order: std.ArrayList(ids.BlockId) = .empty,
        block_names: std.ArrayList(ids.SymbolId) = .empty,
        insts: std.ArrayList(Inst) = .empty,
        inst_spans: std.ArrayList(TextSpan) = .empty,
        inst_locs: std.ArrayList(u32) = .empty,
        inst_extras: std.ArrayList(InstExtra) = .empty,
        values: std.ArrayList(Value) = .empty,
        value_names: std.ArrayList(ids.SymbolId) = .empty,
        operand_pool: std.ArrayList(ids.ValueId) = .empty,
        rich_operand_pool: std.ArrayList(Operand) = .empty,
        result_pool: std.ArrayList(ids.ValueId) = .empty,
        edge_arg_pool: std.ArrayList(Operand) = .empty,
        switch_cases: std.ArrayList(SwitchCase) = .empty,
        shuffle_indices: std.ArrayList(u32) = .empty,
    };

    pub fn deinit(self: *FunctionBuffers, allocator: std.mem.Allocator) void {
        inline for (comptime std.meta.fieldNames(Lists)) |name| @field(self.lists, name).deinit(allocator);
        self.block_insts.deinit(allocator);
    }

    /// Moves the lists of `func` (normally only its parameter values) into the reusable buffers.
    pub fn lend(self: *FunctionBuffers, func: *Function, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        inline for (comptime std.meta.fieldNames(Lists)) |name| try lendList(&@field(self.lists, name), &@field(func, name), allocator);
    }

    /// Takes the buffers back and leaves exact-size copies in `func`. On failure `func` stays valid
    /// and owns every list it still refers to.
    pub fn reclaim(self: *FunctionBuffers, func: *Function, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        inline for (comptime std.meta.fieldNames(Lists)) |name| try reclaimList(&@field(self.lists, name), &@field(func, name), allocator);
    }

    pub fn lendBlock(self: *FunctionBuffers, block: *Block, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        try lendList(&self.block_insts, &block.insts, allocator);
    }

    pub fn reclaimBlock(self: *FunctionBuffers, block: *Block, allocator: std.mem.Allocator) error{OutOfMemory}!void {
        try reclaimList(&self.block_insts, &block.insts, allocator);
        try trimList(&block.params, allocator);
    }

    fn lendList(buffer: anytype, list: @TypeOf(buffer), allocator: std.mem.Allocator) error{OutOfMemory}!void {
        std.debug.assert(buffer.items.len == 0);
        try buffer.appendSlice(allocator, list.items);
        list.deinit(allocator);
        list.* = buffer.*;
        buffer.* = .empty;
    }

    fn reclaimList(buffer: anytype, list: @TypeOf(buffer), allocator: std.mem.Allocator) error{OutOfMemory}!void {
        std.debug.assert(buffer.capacity == 0);
        var exact: @TypeOf(list.*) = .empty;
        if (list.items.len != 0) {
            exact = try .initCapacity(allocator, list.items.len);
            exact.appendSliceAssumeCapacity(list.items);
        }
        buffer.* = list.*;
        buffer.clearRetainingCapacity();
        list.* = exact;
    }
};

/// Shrinks a finished list to its exact size.
pub fn trimList(list: anytype, allocator: std.mem.Allocator) error{OutOfMemory}!void {
    if (list.capacity == list.items.len) return;
    if (list.items.len == 0) return list.clearAndFree(allocator);
    list.items = if (allocator.remap(list.allocatedSlice(), list.items.len)) |m| m else copy: {
        const exact = try allocator.dupe(std.meta.Child(@TypeOf(list.items)), list.items);
        allocator.free(list.allocatedSlice());
        break :copy exact;
    };
    list.capacity = list.items.len;
}

/// Top-level HIR module owning immutable symbol/type storage, functions, and revisions.
pub const Module = struct {
    ctx: *context.Context,
    arena: std.heap.ArenaAllocator,
    symbols: arena_mod.StringInterner = .{},
    types: types.TypePool,
    name: ids.SymbolId = .invalid,
    hir_major: u16 = 0,
    hir_minor: u16 = 1,
    requires_simd: bool = false,
    requires_atomics: bool = false,
    target_triple: ?[]const u8 = null,
    type_aliases: std.ArrayList(TypeAlias) = .empty,
    globals: std.ArrayList(Global) = .empty,
    global_init_pool: std.ArrayList(GlobalInit) = .empty,
    limit_hit: ?limits_mod.Limit = null,
    functions: std.ArrayList(Function) = .empty,
    files: std.ArrayList(SourceFile) = .empty,
    locs: std.ArrayList(Loc) = .empty,
    loc_ids: std.AutoHashMapUnmanaged(Loc, u32) = .empty,
    /// The 128/64-bit division step added by `opt/expand_scalar.zig`, or invalid. A function of that
    /// name written by the user is not noted here.
    div_step: ids.SymbolId = .invalid,
    /// The function whose `tailcall` made lowering fail with `UnsupportedTailCall`.
    refused_tail: ids.SymbolId = .invalid,
    revision: ids.Revision = .initial,
    verified_revision: ?ids.Revision = null,

    pub fn init(ctx: *context.Context) ModuleError!Module {
        var arena = std.heap.ArenaAllocator.init(ctx.allocator);
        errdefer arena.deinit();

        var type_pool = try types.TypePool.init(ctx.allocator, ctx.limits);
        errdefer type_pool.deinit();

        ctx.acquireChild();
        return .{
            .ctx = ctx,
            .arena = arena,
            .types = type_pool,
        };
    }

    pub fn deinit(self: *Module) void {
        for (self.functions.items) |*func| {
            func.deinit(self.ctx.allocator);
        }
        self.functions.deinit(self.ctx.allocator);
        self.files.deinit(self.ctx.allocator);
        self.locs.deinit(self.ctx.allocator);
        self.loc_ids.deinit(self.ctx.allocator);
        self.type_aliases.deinit(self.ctx.allocator);
        self.globals.deinit(self.ctx.allocator);
        self.global_init_pool.deinit(self.ctx.allocator);
        self.symbols.deinit(self.ctx.allocator);
        self.types.deinit();
        self.arena.deinit();
        self.ctx.releaseChild();
    }

    /// What `sym` names outside of this module, if anything.
    pub fn externKind(self: *const Module, sym: ids.SymbolId) ?enum { func, global } {
        for (self.functions.items) |*f| if (ids.SymbolId.eql(f.name, sym)) return if (f.is_declaration) .func else null;
        for (self.globals.items) |*g| if (ids.SymbolId.eql(g.name, sym)) return if (g.is_extern) .global else null;
        return null;
    }

    pub fn tlsGlobal(self: *const Module, sym: ids.SymbolId) ?*const Global {
        for (self.globals.items) |*g| if (ids.SymbolId.eql(g.name, sym)) return if (g.attrs.is_tls) g else null;
        return null;
    }

    /// Whether other linked files can see the definition of `sym`.
    fn isExported(self: *const Module, sym: ids.SymbolId) bool {
        for (self.functions.items) |*f| if (ids.SymbolId.eql(f.name, sym)) return f.attrs.is_export;
        for (self.globals.items) |*g| if (ids.SymbolId.eql(g.name, sym)) return g.attrs.is_export;
        return false;
    }

    /// Whether the address of `sym` must come from the GOT. `shared`: the code goes into an ELF shared
    /// library, where the program may hold the one valid address of anything exported: a copy of a
    /// variable, or its own entry for a function.
    pub fn needsGot(self: *const Module, format: target_mod.ObjectFormat, arch: target_mod.Arch, sym: ids.SymbolId, shared: bool) bool {
        if (format == .coff) return false;
        const outside = self.externKind(sym);
        if (shared and format == .elf) return outside != null or self.isExported(sym);
        return if (arch == .aarch64) outside != null else outside == .func;
    }

    fn limited(self: *Module, limit: limits_mod.Limit) limits_mod.LimitError {
        self.limit_hit = limit;
        return error.ResourceLimitExceeded;
    }

    fn named(self: *Module, err: anytype, limit: limits_mod.Limit) @TypeOf(err) {
        if (err == error.ResourceLimitExceeded) self.limit_hit = limit;
        return err;
    }

    /// The limit behind an `error.ResourceLimitExceeded` of this module, its types or functions.
    pub fn limitHit(self: *const Module) ?limits_mod.Limit {
        if (self.limit_hit orelse self.types.limit_hit) |l| return l;
        return for (self.functions.items) |*f| {
            if (f.limit_hit) |l| break l;
        } else null;
    }

    pub fn internSymbol(self: *Module, text: []const u8) arena_mod.StringInterner.InternError!ids.SymbolId {
        const res = self.symbols.intern(
            self.ctx.allocator,
            self.arena.allocator(),
            text,
            self.ctx.limits.max_symbols,
        ) catch |err| return self.named(err, .max_symbols);
        if (res.inserted) {
            _ = self.bumpRevision();
        }
        return res.id;
    }

    pub fn setHeader(self: *Module, major: u16, minor: u16, name_text: []const u8, target_triple: ?[]const u8) !void {
        self.hir_major = major;
        self.hir_minor = minor;
        self.name = try self.internSymbol(name_text);
        if (target_triple) |triple| {
            self.target_triple = try self.arena.allocator().dupe(u8, triple);
        } else {
            self.target_triple = null;
        }
        _ = self.bumpRevision();
    }

    /// Adds a source file. Its number is free and not 0, its name not empty and without control characters.
    pub fn addFile(self: *Module, number: u32, name: []const u8) !void {
        if (self.files.items.len >= self.ctx.limits.max_symbols) return self.limited(.max_symbols);
        try self.files.append(self.ctx.allocator, .{ .number = number, .name = try self.arena.allocator().dupe(u8, name) });
        _ = self.bumpRevision();
    }

    pub fn hasFile(self: *const Module, number: u32) bool {
        return for (self.files.items) |f| {
            if (f.number == number) break true;
        } else false;
    }

    pub fn validFileName(name: []const u8) bool {
        for (name) |c| if (c < 0x20 or c == 0x7f) return false;
        return name.len > 0 and name.len <= 4096;
    }

    /// The id of `loc` for `SourceSpan.loc`. Equal places have equal ids.
    pub fn internLoc(self: *Module, loc: Loc) !u32 {
        if (self.loc_ids.get(loc)) |id| return id;
        const id = std.math.cast(u32, self.locs.items.len + 1) orelse return error.IdOverflow;
        try self.locs.append(self.ctx.allocator, loc);
        errdefer _ = self.locs.pop();
        try self.loc_ids.put(self.ctx.allocator, loc, id);
        return id;
    }

    pub fn getLoc(self: *const Module, id: u32) ?Loc {
        return if (id == 0) null else self.locs.items[id - 1];
    }

    pub fn addTypeAlias(self: *Module, name_text: []const u8, ty: ids.TypeId, span: diag.SourceSpan) !void {
        const sym = try self.internSymbol(name_text);
        try self.type_aliases.append(self.ctx.allocator, .{
            .name = sym,
            .ty = ty,
            .span = span,
        });
        _ = self.bumpRevision();
    }

    pub fn findTypeAlias(self: *const Module, name_text: []const u8) ?ids.TypeId {
        const sym = self.symbols.lookup(name_text) orelse return null;
        for (self.type_aliases.items) |alias| {
            if (ids.SymbolId.eql(alias.name, sym)) return alias.ty;
        }
        return null;
    }

    pub fn addGlobal(self: *Module, global: Global) !ids.GlobalId {
        const gid = try ids.GlobalId.fromIndex(self.globals.items.len);
        try self.globals.append(self.ctx.allocator, global);
        _ = self.bumpRevision();
        return gid;
    }

    pub fn appendGlobalInits(self: *Module, inits: []const GlobalInit) error{ IdOverflow, OutOfMemory }!ids.IndexSpan {
        if (inits.len == 0) return .empty;
        if (self.global_init_pool.items.len + inits.len > std.math.maxInt(u32)) return error.IdOverflow;
        const start: u32 = @intCast(self.global_init_pool.items.len);
        try self.global_init_pool.appendSlice(self.ctx.allocator, inits);
        return .{ .start = start, .len = @intCast(inits.len) };
    }

    pub fn createFunction(
        self: *Module,
        name_text: []const u8,
        param_types: []const ids.TypeId,
        result_types: []const ids.TypeId,
        cc: types.CallingConv,
        is_declaration: bool,
    ) ModuleError!ids.FuncId {
        if (self.functions.items.len >= self.ctx.limits.max_functions) return self.limited(.max_functions);
        const func_id = try ids.FuncId.fromIndex(self.functions.items.len);

        // Functions are large: by a quarter at a time, not by half.
        const n = self.functions.items.len;
        if (n == self.functions.capacity) try self.functions.ensureTotalCapacityPrecise(self.ctx.allocator, n + n / 4 + 4);

        const sym_res = self.symbols.intern(
            self.ctx.allocator,
            self.arena.allocator(),
            name_text,
            self.ctx.limits.max_symbols,
        ) catch |err| return self.named(err, .max_symbols);
        var func = Function.init(
            self.ctx.allocator,
            sym_res.id,
            param_types,
            result_types,
            cc,
            is_declaration,
            &self.types,
            self.ctx.limits,
        ) catch |err| return self.named(err, if (@max(param_types.len, result_types.len) > self.ctx.limits.max_aggregate_fields) .max_aggregate_fields else .max_values_per_func);
        errdefer func.deinit(self.ctx.allocator);

        self.functions.appendAssumeCapacity(func);
        _ = self.bumpRevision();
        return func_id;
    }

    pub fn getFunction(self: *Module, id: ids.FuncId) ?*Function {
        const idx = id.toIndex() orelse return null;
        if (idx >= self.functions.items.len) return null;
        return &self.functions.items[idx];
    }

    pub fn getFunctionConst(self: *const Module, id: ids.FuncId) ?*const Function {
        const idx = id.toIndex() orelse return null;
        if (idx >= self.functions.items.len) return null;
        return &self.functions.items[idx];
    }

    pub fn bumpRevision(self: *Module) ids.Revision {
        self.revision = self.revision.next();
        self.verified_revision = null;
        return self.revision;
    }

    pub fn markVerified(self: *Module) void {
        self.verified_revision = self.revision;
    }

    pub fn isVerified(self: *const Module) bool {
        if (self.verified_revision) |verified| {
            return verified == self.revision;
        }
        return false;
    }
};

test "module ownership, revisions, blocks, values, and context busy guard" {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    {
        var mod = try Module.init(&ctx);
        defer mod.deinit();

        try std.testing.expectEqual(@as(u32, 1), ctx.liveChildren());
        try std.testing.expectError(error.Busy, ctx.deinit());
        try std.testing.expect(!mod.isVerified());

        const fid = try mod.createFunction(
            "add_one",
            &.{types.TypePool.i32_id},
            &.{types.TypePool.i32_id},
            .internal,
            false,
        );
        const rev_after_fn = mod.revision;
        try std.testing.expect(rev_after_fn.raw() > 0);
        mod.markVerified();
        try std.testing.expect(mod.isVerified());

        const func = mod.getFunction(fid).?;
        const entry = try func.createBlock(ctx.allocator, ctx.limits);
        const exit_blk = try func.createBlock(ctx.allocator, ctx.limits);

        try std.testing.expectError(
            error.EntryBlockParamNotAllowed,
            func.addBlockParam(ctx.allocator, entry, types.TypePool.i32_id, &mod.types, ctx.limits),
        );

        const blk_arg = try func.addBlockParam(ctx.allocator, exit_blk, types.TypePool.i32_id, &mod.types, ctx.limits);
        const inst_id = try func.appendInst(
            ctx.allocator,
            entry,
            1,
            types.TypePool.i32_id,
            &.{func.params.items[0]},
            &.{types.TypePool.i32_id},
            &mod.types,
            ctx.limits,
        );

        try std.testing.expectEqual(@as(usize, 1), func.instOperands(inst_id).?.len);
        try std.testing.expectEqual(@as(usize, 1), func.instResults(inst_id).?.len);
        try std.testing.expect(ids.ValueId.eql(blk_arg, func.blocks.items[exit_blk.toIndex().?].params.items[0]));

        _ = mod.bumpRevision();
        try std.testing.expect(!mod.isVerified());
        try std.testing.expect(mod.revision.raw() > rev_after_fn.raw());
    }

    try std.testing.expectEqual(@as(u32, 0), ctx.liveChildren());
}

test "module resource limits and negative validation" {
    var ctx = context.Context.init(std.testing.allocator, .{
        .max_functions = 1,
        .max_blocks_per_func = 1,
        .max_insts_per_func = 1,
        .max_values_per_func = 2,
    });
    defer ctx.deinit() catch unreachable;

    var mod = try Module.init(&ctx);
    defer mod.deinit();

    try std.testing.expectError(
        error.InvalidType,
        mod.createFunction("bad", &.{types.TypePool.void_id}, &.{}, .internal, false),
    );

    const fid = try mod.createFunction("f0", &.{types.TypePool.i32_id}, &.{types.TypePool.i32_id}, .internal, false);
    try std.testing.expectError(
        error.ResourceLimitExceeded,
        mod.createFunction("f1", &.{}, &.{}, .internal, false),
    );

    const func = mod.getFunction(fid).?;
    const b0 = try func.createBlock(ctx.allocator, ctx.limits);
    try std.testing.expectError(error.ResourceLimitExceeded, func.createBlock(ctx.allocator, ctx.limits));

    try std.testing.expectError(
        error.InvalidValue,
        func.appendInst(ctx.allocator, b0, 1, types.TypePool.i32_id, &.{.invalid}, &.{}, &mod.types, ctx.limits),
    );
    try std.testing.expectError(
        error.InvalidBlock,
        func.appendInst(ctx.allocator, .invalid, 1, types.TypePool.i32_id, &.{}, &.{}, &mod.types, ctx.limits),
    );

    _ = try func.appendInst(
        ctx.allocator,
        b0,
        1,
        types.TypePool.i32_id,
        &.{func.params.items[0]},
        &.{types.TypePool.i32_id},
        &mod.types,
        ctx.limits,
    );
    try std.testing.expectError(
        error.ResourceLimitExceeded,
        func.appendInst(ctx.allocator, b0, 2, types.TypePool.i32_id, &.{}, &.{}, &mod.types, ctx.limits),
    );
}

fn moduleOomScenario(allocator: std.mem.Allocator) !void {
    var ctx = context.Context.init(allocator, .{});
    defer ctx.deinit() catch unreachable;

    var mod = try Module.init(&ctx);
    defer mod.deinit();

    const pair_ty = try mod.types.internStruct(&.{ types.TypePool.i32_id, types.TypePool.i64_id }, false);
    const fid = try mod.createFunction("sum_pair", &.{pair_ty}, &.{types.TypePool.i64_id}, .c, false);
    const func = mod.getFunction(fid).?;
    const entry = try func.createBlock(ctx.allocator, ctx.limits);
    const cont = try func.createBlock(ctx.allocator, ctx.limits);
    const arg = try func.addBlockParam(ctx.allocator, cont, types.TypePool.i64_id, &mod.types, ctx.limits);
    _ = try func.appendInst(
        ctx.allocator,
        entry,
        10,
        types.TypePool.i64_id,
        &.{func.params.items[0]},
        &.{types.TypePool.i64_id},
        &mod.types,
        ctx.limits,
    );
    _ = try func.appendInst(
        ctx.allocator,
        cont,
        11,
        types.TypePool.void_id,
        &.{arg},
        &.{},
        &mod.types,
        ctx.limits,
    );
}

test "module exhaustive oom cleanup" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, moduleOomScenario, .{});
}
