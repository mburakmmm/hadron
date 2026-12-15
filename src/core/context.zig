const std = @import("std");
const limits_mod = @import("limits.zig");

/// Compiler context owning allocator injection, resource limits, and child lifetime tracking.
pub const Context = struct {
    allocator: std.mem.Allocator,
    limits: limits_mod.ResourceLimits,
    live_children: u32 = 0,

    pub fn init(allocator: std.mem.Allocator, limits: limits_mod.ResourceLimits) Context {
        return .{
            .allocator = allocator,
            .limits = limits,
            .live_children = 0,
        };
    }

    pub fn acquireChild(self: *Context) void {
        self.live_children += 1;
    }

    pub fn releaseChild(self: *Context) void {
        std.debug.assert(self.live_children > 0);
        self.live_children -= 1;
    }

    pub fn liveChildren(self: *const Context) u32 {
        return self.live_children;
    }

    /// Destroys the context only if no child handles remain live.
    pub fn deinit(self: *Context) error{Busy}!void {
        if (self.live_children != 0) return error.Busy;
    }
};

test "context busy check on live children" {
    var ctx = Context.init(std.testing.allocator, .{});
    try std.testing.expectEqual(@as(u32, 0), ctx.liveChildren());

    ctx.acquireChild();
    try std.testing.expectEqual(@as(u32, 1), ctx.liveChildren());
    try std.testing.expectError(error.Busy, ctx.deinit());

    ctx.releaseChild();
    try std.testing.expectEqual(@as(u32, 0), ctx.liveChildren());
    try ctx.deinit();
}
