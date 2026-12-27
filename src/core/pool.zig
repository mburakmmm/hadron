//! Allocator for one compilation (M05P/P6.C1): size classes with free lists over chunks of the
//! parent allocator. Not thread-safe; one compilation uses one thread. Freed memory is reused by
//! the pool and returned to the parent only by `deinit`, blocks above `max_small` go to the parent
//! directly. A function's lists change their size when it is optimized, and the places of the old
//! ones would wait for lists of their size: before the pool asks for a new chunk it cuts a larger
//! free block (P5.4). A compilation makes hundreds of small short-lived allocations per function, which a
//! general-purpose allocator pays with a quarter of the O2 compile time.

const std = @import("std");
const Alignment = std.mem.Alignment;

pub const Pool = struct {
    parent: std.mem.Allocator,
    /// Unused end of the newest chunk.
    bump: usize = 0,
    end: usize = 0,
    chunks: ?*Chunk = null,
    next_chunk: usize = min_chunk,
    free_lists: [class_count]?*Node = @splat(null),

    const Node = struct { next: ?*Node };
    const Chunk = struct { next: ?*Chunk, len: usize };

    /// Every block starts at a multiple of this.
    const grain = 16;
    const grain_align: Alignment = .fromByteUnits(grain);
    /// Blocks up to `4 * grain` have a class per grain, larger ones four classes per doubling.
    const max_small = 32 << 10;
    const class_count = classOf(max_small) + 1;
    const min_chunk = 64 << 10;
    const max_chunk = 1 << 20;

    pub fn init(parent: std.mem.Allocator) Pool {
        return .{ .parent = parent };
    }

    /// Returns all chunks. Blocks above `max_small` must have been freed by their owners.
    pub fn deinit(self: *Pool) void {
        var it = self.chunks;
        while (it) |c| {
            it = c.next;
            const bytes: [*]align(grain) u8 = @ptrCast(@alignCast(c));
            self.parent.rawFree(bytes[0..c.len], grain_align, @returnAddress());
        }
        self.* = undefined;
    }

    pub fn allocator(self: *Pool) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn classOf(len: usize) usize {
        const g = (len - 1) / grain;
        if (g < 4) return g;
        const log = std.math.log2_int(usize, g);
        return (log - 1) * 4 + ((g >> @intCast(log - 2)) & 3);
    }

    fn classSize(class: usize) usize {
        if (class < 4) return (class + 1) * grain;
        const log = class / 4 + 1;
        return ((class & 3) + 5) << @intCast(log - 2 + std.math.log2_int(usize, grain));
    }

    fn isSmall(len: usize, alignment: Alignment) bool {
        return len <= max_small and alignment.toByteUnits() <= grain;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: Alignment, ra: usize) ?[*]u8 {
        const self: *Pool = @ptrCast(@alignCast(ctx));
        if (!isSmall(len, alignment)) return self.parent.rawAlloc(len, alignment, ra);
        const class = classOf(len);
        if (self.free_lists[class]) |n| {
            self.free_lists[class] = n.next;
            return @ptrCast(n);
        }
        const size = classSize(class);
        if (self.end - self.bump < size) {
            if (self.cut(class)) |p| return p;
            if (!self.grow(ra)) return null;
        }
        const p = self.bump;
        self.bump += size;
        return @ptrFromInt(p);
    }

    /// A block of `class` from the smallest free block above it.
    fn cut(self: *Pool, class: usize) ?[*]u8 {
        for (self.free_lists[class + 1 ..], class + 1..) |head, from| {
            const n = head orelse continue;
            self.free_lists[from] = n.next;
            const at = @intFromPtr(n);
            self.keep(at + classSize(class), at + classSize(from));
            return @ptrCast(n);
        }
        return null;
    }

    /// Puts the free memory from `start` to `end` into the lists.
    fn keep(self: *Pool, start: usize, end: usize) void {
        var at = start;
        while (end - at >= grain) {
            var class = classOf(@min(end - at, max_small));
            if (classSize(class) > end - at) class -= 1;
            const n: *Node = @ptrFromInt(at);
            n.next = self.free_lists[class];
            self.free_lists[class] = n;
            at += classSize(class);
        }
    }

    fn grow(self: *Pool, ra: usize) bool {
        const len = self.next_chunk;
        const bytes = self.parent.rawAlloc(len, grain_align, ra) orelse return false;
        // What is left of the old chunk still serves small blocks.
        self.keep(self.bump, self.end);
        const c: *Chunk = @ptrCast(@alignCast(bytes));
        c.* = .{ .next = self.chunks, .len = len };
        self.chunks = c;
        self.bump = @intFromPtr(bytes) + grain;
        self.end = @intFromPtr(bytes) + len;
        self.next_chunk = @min(len * 2, max_chunk);
        return true;
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) bool {
        const self: *Pool = @ptrCast(@alignCast(ctx));
        const small = isSmall(memory.len, alignment);
        if (small != isSmall(new_len, alignment)) return false;
        if (!small) return self.parent.rawResize(memory, alignment, new_len, ra);
        return classOf(memory.len) == classOf(new_len);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *Pool = @ptrCast(@alignCast(ctx));
        if (!isSmall(memory.len, alignment) and !isSmall(new_len, alignment)) return self.parent.rawRemap(memory, alignment, new_len, ra);
        return if (resize(ctx, memory, alignment, new_len, ra)) memory.ptr else null;
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: Alignment, ra: usize) void {
        const self: *Pool = @ptrCast(@alignCast(ctx));
        if (!isSmall(memory.len, alignment)) return self.parent.rawFree(memory, alignment, ra);
        const class = classOf(memory.len);
        const n: *Node = @ptrCast(@alignCast(memory.ptr));
        n.next = self.free_lists[class];
        self.free_lists[class] = n;
    }
};

test "pool size classes cover every length" {
    var len: usize = 1;
    while (len <= Pool.max_small) : (len += 1) {
        const c = Pool.classOf(len);
        try std.testing.expect(Pool.classSize(c) >= len);
        try std.testing.expect(Pool.classSize(c) % Pool.grain == 0);
        if (c > 0) try std.testing.expect(Pool.classSize(c - 1) < len);
    }
}

test "pool random alloc, resize and free keep every block intact" {
    var pool = Pool.init(std.testing.allocator);
    defer pool.deinit();
    const a = pool.allocator();
    var prng = std.Random.DefaultPrng.init(7);
    const r = prng.random();
    var live: [200][]u8 = @splat(&.{});
    var tag: [200]u8 = @splat(0);
    for (0..20000) |step| {
        const i = r.uintLessThan(usize, live.len);
        for (live[i]) |b| try std.testing.expectEqual(tag[i], b);
        const len = if (r.uintLessThan(u8, 16) == 0) r.uintLessThan(usize, 80 << 10) else r.uintLessThan(usize, 600);
        if (r.boolean()) {
            const old = @min(live[i].len, len);
            live[i] = try a.realloc(live[i], len);
            for (live[i][0..old]) |b| try std.testing.expectEqual(tag[i], b);
        } else {
            a.free(live[i]);
            live[i] = try a.alloc(u8, len);
        }
        tag[i] = @truncate(step);
        @memset(live[i], tag[i]);
    }
    for (live) |b| a.free(b);
    const page = try a.alignedAlloc(u8, .fromByteUnits(4096), 100);
    try std.testing.expect(@intFromPtr(page.ptr) % 4096 == 0);
    a.free(page);
}

test "P5.4 pool: freed blocks serve other sizes before the pool grows" {
    var pool = Pool.init(std.testing.allocator);
    defer pool.deinit();
    const a = pool.allocator();
    // Ten rounds of lists that get a little smaller each time, as when a module is optimized.
    var lists: [100][]u8 = undefined;
    for (&lists) |*l| l.* = try a.alloc(u8, 2560);
    const chunks = struct {
        fn count(p: *const Pool) usize {
            var n: usize = 0;
            var it = p.chunks;
            while (it) |c| : (it = c.next) n += c.len;
            return n;
        }
    }.count;
    const before = chunks(&pool);
    for (1..11) |round| for (&lists) |*l| {
        const next = try a.alloc(u8, 2560 - 200 * round);
        @memset(next, @truncate(round));
        a.free(l.*);
        l.* = next;
    };
    for (lists) |l| for (l) |b| try std.testing.expectEqual(10, b);
    try std.testing.expectEqual(before, chunks(&pool));
    for (lists) |l| a.free(l);
}

test "pool reports a parent out of memory" {
    var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = 0 });
    var pool = Pool.init(failing.allocator());
    defer pool.deinit();
    try std.testing.expectError(error.OutOfMemory, pool.allocator().alloc(u8, 10));
    try std.testing.expectError(error.OutOfMemory, pool.allocator().alloc(u8, 100_000));
}
