const std = @import("std");

/// Byte-offset and 1-based line/column span in HIR text.
pub const SourceSpan = struct {
    start: u32 = 0,
    end: u32 = 0,
    line: u32 = 1,
    col: u32 = 1,
    /// M06/R02d: `Module.locs` entry + 1 of the program text that an instruction came from (`loc`);
    /// 0 = unknown. It travels with the span through the passes.
    loc: u32 = 0,
};

pub const Severity = enum {
    @"error",
    warning,
    note,

    pub fn name(self: Severity) []const u8 {
        return switch (self) {
            .@"error" => "error",
            .warning => "warning",
            .note => "note",
        };
    }
};

pub const Diagnostic = struct {
    code: []const u8,
    severity: Severity,
    span: ?SourceSpan = null,
    function: ?[]const u8 = null,
    block: ?[]const u8 = null,
    message: []const u8,
};

/// Bounded diagnostic collector with arena-owned messages and deterministic order.
pub const DiagnosticBag = struct {
    backing_allocator: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    items: std.ArrayList(Diagnostic) = .empty,
    max_diagnostics: u32,
    truncated: bool = false,
    error_count: u32 = 0,

    pub fn init(backing_allocator: std.mem.Allocator, max_diagnostics: u32) DiagnosticBag {
        return .{
            .backing_allocator = backing_allocator,
            .arena = std.heap.ArenaAllocator.init(backing_allocator),
            .max_diagnostics = max_diagnostics,
        };
    }

    pub fn deinit(self: *DiagnosticBag) void {
        self.items.deinit(self.backing_allocator);
        self.arena.deinit();
    }

    pub fn clear(self: *DiagnosticBag) void {
        self.items.clearRetainingCapacity();
        _ = self.arena.reset(.retain_capacity);
        self.truncated = false;
        self.error_count = 0;
    }

    pub fn count(self: *const DiagnosticBag) usize {
        return self.items.items.len;
    }

    pub fn hasErrors(self: *const DiagnosticBag) bool {
        return self.error_count > 0;
    }

    pub fn add(
        self: *DiagnosticBag,
        code: []const u8,
        severity: Severity,
        span: ?SourceSpan,
        function: ?[]const u8,
        block: ?[]const u8,
        comptime fmt: []const u8,
        args: anytype,
    ) error{OutOfMemory}!void {
        if (severity == .@"error") {
            self.error_count = self.error_count +| 1;
        }
        if (self.items.items.len >= @as(usize, self.max_diagnostics)) {
            self.truncated = true;
            return;
        }

        try self.items.ensureUnusedCapacity(self.backing_allocator, 1);
        const arena_alloc = self.arena.allocator();
        const owned_code = try arena_alloc.dupe(u8, code);
        const owned_fn = if (function) |f| try arena_alloc.dupe(u8, f) else null;
        const owned_blk = if (block) |b| try arena_alloc.dupe(u8, b) else null;
        const owned_msg = try std.fmt.allocPrint(arena_alloc, fmt, args);

        self.items.appendAssumeCapacity(.{
            .code = owned_code,
            .severity = severity,
            .span = span,
            .function = owned_fn,
            .block = owned_blk,
            .message = owned_msg,
        });
    }

    pub fn addError(
        self: *DiagnosticBag,
        code: []const u8,
        span: ?SourceSpan,
        comptime fmt: []const u8,
        args: anytype,
    ) error{OutOfMemory}!void {
        return self.add(code, .@"error", span, null, null, fmt, args);
    }
};

test "diagnostic bag limits, spans, and truncation" {
    var bag = DiagnosticBag.init(std.testing.allocator, 2);
    defer bag.deinit();

    try bag.addError("HIR-E001", .{ .start = 0, .end = 5, .line = 1, .col = 1 }, "first {s}", .{"err"});
    try bag.add("HIR-W001", .warning, null, "foo", "entry", "second", .{});
    try bag.addError("HIR-E002", null, "third", .{});

    try std.testing.expect(bag.hasErrors());
    try std.testing.expect(bag.truncated);
    try std.testing.expectEqual(@as(usize, 2), bag.count());
    try std.testing.expectEqual(@as(u32, 2), bag.error_count);
    try std.testing.expectEqualStrings("HIR-E001", bag.items.items[0].code);
    try std.testing.expectEqualStrings("first err", bag.items.items[0].message);
    try std.testing.expectEqual(@as(u32, 1), bag.items.items[0].span.?.line);
}

fn diagOomScenario(allocator: std.mem.Allocator) !void {
    var bag = DiagnosticBag.init(allocator, 8);
    defer bag.deinit();
    try bag.addError("HIR-E005", .{ .start = 1, .end = 3, .line = 1, .col = 2 }, "unexpected token '{s}'", .{"foo"});
    try bag.add("HIR-E021", .@"error", null, "sum", "entry", "type mismatch", .{});
}

test "diagnostic bag oom cleanup" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, diagOomScenario, .{});
}
