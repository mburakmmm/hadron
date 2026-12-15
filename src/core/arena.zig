const std = @import("std");
const ids = @import("ids.zig");
const limits_mod = @import("limits.zig");

/// Pass-scoped or temporary scratch arena that retains capacity across resets.
pub const ScratchArena = struct {
    arena: std.heap.ArenaAllocator,

    pub fn init(backing: std.mem.Allocator) ScratchArena {
        return .{
            .arena = std.heap.ArenaAllocator.init(backing),
        };
    }

    pub fn deinit(self: *ScratchArena) void {
        self.arena.deinit();
    }

    pub fn allocator(self: *ScratchArena) std.mem.Allocator {
        return self.arena.allocator();
    }

    pub fn reset(self: *ScratchArena) void {
        _ = self.arena.reset(.retain_capacity);
    }
};

/// Deterministic string interner assigning dense `SymbolId` handles.
/// String byte storage lives in the caller-provided immutable arena; index metadata
/// uses `backing_allocator`.
pub const StringInterner = struct {
    entries: std.ArrayList([]const u8) = .empty,
    lookup_map: std.StringHashMapUnmanaged(ids.SymbolId) = .empty,

    pub const InternError = limits_mod.LimitError || error{
        IdOverflow,
        OutOfMemory,
    };

    pub const InternResult = struct {
        id: ids.SymbolId,
        inserted: bool,
    };

    pub fn deinit(self: *StringInterner, backing_allocator: std.mem.Allocator) void {
        self.lookup_map.deinit(backing_allocator);
        self.entries.deinit(backing_allocator);
    }

    pub fn count(self: *const StringInterner) usize {
        return self.entries.items.len;
    }

    pub fn lookup(self: *const StringInterner, text: []const u8) ?ids.SymbolId {
        return self.lookup_map.get(text);
    }

    pub fn resolve(self: *const StringInterner, id: ids.SymbolId) ?[]const u8 {
        const idx = id.toIndex() orelse return null;
        if (idx >= self.entries.items.len) return null;
        return self.entries.items[idx];
    }

    pub fn intern(
        self: *StringInterner,
        backing_allocator: std.mem.Allocator,
        arena_allocator: std.mem.Allocator,
        text: []const u8,
        max_symbols: u32,
    ) InternError!InternResult {
        if (self.lookup_map.get(text)) |existing| {
            return .{ .id = existing, .inserted = false };
        }

        try limits_mod.ResourceLimits.checkCount(self.entries.items.len, max_symbols);
        const new_id = try ids.SymbolId.fromIndex(self.entries.items.len);

        // Reserve container capacity before copying string bytes so OOM leaves zero partial state.
        try self.entries.ensureUnusedCapacity(backing_allocator, 1);
        try self.lookup_map.ensureUnusedCapacity(backing_allocator, 1);

        const owned_text = try arena_allocator.dupe(u8, text);
        self.entries.appendAssumeCapacity(owned_text);
        self.lookup_map.putAssumeCapacityNoClobber(owned_text, new_id);
        return .{ .id = new_id, .inserted = true };
    }
};

test "scratch arena reset and reuse" {
    var scratch = ScratchArena.init(std.testing.allocator);
    defer scratch.deinit();

    const a = try scratch.allocator().alloc(u8, 64);
    @memset(a, 0xaa);
    scratch.reset();
    const b = try scratch.allocator().alloc(u8, 32);
    @memset(b, 0xbb);
}

test "string interner deterministic ids and limits" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var interner: StringInterner = .{};
    defer interner.deinit(std.testing.allocator);

    const r0 = try interner.intern(std.testing.allocator, arena.allocator(), "main", 2);
    try std.testing.expect(r0.inserted);
    try std.testing.expectEqual(@as(?usize, 0), r0.id.toIndex());

    const r0_dup = try interner.intern(std.testing.allocator, arena.allocator(), "main", 2);
    try std.testing.expect(!r0_dup.inserted);
    try std.testing.expect(ids.SymbolId.eql(r0.id, r0_dup.id));

    const r1 = try interner.intern(std.testing.allocator, arena.allocator(), "helper", 2);
    try std.testing.expect(r1.inserted);
    try std.testing.expectEqual(@as(?usize, 1), r1.id.toIndex());

    // Existing symbol still resolves even at capacity.
    const r1_dup = try interner.intern(std.testing.allocator, arena.allocator(), "helper", 2);
    try std.testing.expect(!r1_dup.inserted);

    // New symbol exceeds max_symbols.
    try std.testing.expectError(
        error.ResourceLimitExceeded,
        interner.intern(std.testing.allocator, arena.allocator(), "overflow", 2),
    );
    try std.testing.expectEqual(@as(usize, 2), interner.count());
    try std.testing.expectEqualStrings("main", interner.resolve(r0.id).?);
    try std.testing.expectEqualStrings("helper", interner.resolve(r1.id).?);
    try std.testing.expectEqual(@as(?[]const u8, null), interner.resolve(.invalid));
}

fn internerOomScenario(allocator: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();

    var interner: StringInterner = .{};
    defer interner.deinit(allocator);

    _ = try interner.intern(allocator, arena.allocator(), "alpha", 16);
    _ = try interner.intern(allocator, arena.allocator(), "beta", 16);
    _ = try interner.intern(allocator, arena.allocator(), "alpha", 16);
    _ = try interner.intern(allocator, arena.allocator(), "gamma", 16);
}

test "string interner oom cleanup" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, internerOomScenario, .{});
}
