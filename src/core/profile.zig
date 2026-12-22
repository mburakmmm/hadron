//! Compile-phase profiler (M05P/P1.1). Optional and caller-owned: compilation entry points take a
//! `?*CompileProfile` and do no timing work when it is null. One profile is used by one thread at a
//! time (not thread-safe). Times accumulate across calls so a harness can profile a whole module or
//! a batch of modules; counters are deterministic for identical inputs and options.

const std = @import("std");

/// Compilation phases, in pipeline order. `parse` and `verify` are recorded by the caller (the
/// front end is not part of `aot`); every other phase is recorded by the optimizer or AOT driver.
pub const Phase = enum(u8) {
    parse,
    verify,
    /// O1 scalar cleanup rounds (folding, inlining, LICM, induction simplification, DCE).
    opt_scalar,
    /// Bounded e-graph rewriting and the scalar re-clean that follows it.
    opt_egraph,
    /// Loop + SLP vectorization and the effects-preserving DCE of their leftovers.
    opt_vectorize,
    /// O3 loop unrolling.
    opt_unroll,
    /// Pipeline-level HIR re-verification between stages (verification a stage runs internally is
    /// counted in that stage).
    opt_verify,
    /// HIR -> MIR instruction selection.
    isel,
    /// Target MIR combines before allocation (AArch64 at O1+).
    mir_combine,
    /// Register allocation, including spill/reload and parallel-copy insertion.
    regalloc,
    /// Frame layout and machine-code encoding.
    emit,
    /// Fixup resolution, symbol creation and image validation.
    image_finalize,
    /// Mach-O / ELF / COFF object serialization.
    object_write,

    pub const count = @typeInfo(Phase).@"enum".field_names.len;
};

pub const CompileProfile = struct {
    io: std.Io,
    /// Accumulated nanoseconds per phase.
    ns: [Phase.count]u64 = @splat(0),
    /// Number of times each phase was entered.
    calls: [Phase.count]u32 = @splat(0),
    /// MIR instructions produced by instruction selection (before allocation).
    mir_insts: u64 = 0,
    /// Spill stores and reloads inserted by the register allocator.
    spill_stores: u64 = 0,
    spill_reloads: u64 = 0,
    /// Register moves the allocator removed (copy/tie in one register) and those left (M05P/P2.3).
    moves_coalesced: u64 = 0,
    moves_left: u64 = 0,
    /// Machine-code bytes emitted for function bodies.
    code_bytes: u64 = 0,
    /// Functions compiled to machine code.
    functions: u32 = 0,

    pub fn init(io: std.Io) CompileProfile {
        return .{ .io = io };
    }

    pub fn reset(self: *CompileProfile) void {
        self.* = .{ .io = self.io };
    }

    pub fn totalNs(self: *const CompileProfile) u64 {
        var t: u64 = 0;
        for (self.ns) |v| t += v;
        return t;
    }

    pub fn phaseNs(self: *const CompileProfile, phase: Phase) u64 {
        return self.ns[@backingInt(phase)];
    }

    pub fn phaseCalls(self: *const CompileProfile, phase: Phase) u32 {
        return self.calls[@backingInt(phase)];
    }

    /// Adds every phase time and counter of `other` into `self`.
    pub fn add(self: *CompileProfile, other: *const CompileProfile) void {
        for (&self.ns, other.ns) |*a, b| a.* += b;
        for (&self.calls, other.calls) |*a, b| a.* += b;
        self.mir_insts += other.mir_insts;
        self.spill_stores += other.spill_stores;
        self.spill_reloads += other.spill_reloads;
        self.moves_coalesced += other.moves_coalesced;
        self.moves_left += other.moves_left;
        self.code_bytes += other.code_bytes;
        self.functions += other.functions;
    }
};

/// Start of a timed region; inert when the profile is null.
pub const Mark = struct {
    profile: ?*CompileProfile,
    start: std.Io.Timestamp,

    pub fn end(self: Mark, phase: Phase) void {
        const p = self.profile orelse return;
        const now = std.Io.Clock.awake.now(p.io);
        const d = self.start.durationTo(now).toNanoseconds();
        p.ns[@backingInt(phase)] += if (d > 0) @intCast(d) else 0;
        p.calls[@backingInt(phase)] += 1;
    }
};

pub fn begin(profile: ?*CompileProfile) Mark {
    const p = profile orelse return .{ .profile = null, .start = .zero };
    return .{ .profile = p, .start = std.Io.Clock.awake.now(p.io) };
}

/// Allocator wrapper that tracks live and peak heap bytes requested through it (P1.1 peak-memory
/// measurement of compilation). Not thread-safe; wraps any child allocator.
pub const CountingAllocator = struct {
    child: std.mem.Allocator,
    live: usize = 0,
    peak: usize = 0,
    allocations: u64 = 0,

    pub fn init(child: std.mem.Allocator) CountingAllocator {
        return .{ .child = child };
    }

    pub fn allocator(self: *CountingAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    /// Restarts peak tracking from the current live size.
    pub fn resetPeak(self: *CountingAllocator) void {
        self.peak = self.live;
        self.allocations = 0;
    }

    const vtable: std.mem.Allocator.VTable = .{ .alloc = alloc, .resize = resize, .remap = remap, .free = free };

    fn grow(self: *CountingAllocator, old: usize, new: usize) void {
        self.live = self.live - old + new;
        if (self.live > self.peak) self.peak = self.live;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        const p = self.child.rawAlloc(len, alignment, ret_addr) orelse return null;
        self.allocations += 1;
        self.grow(0, len);
        return p;
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        if (!self.child.rawResize(memory, alignment, new_len, ret_addr)) return false;
        self.grow(memory.len, new_len);
        return true;
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        const p = self.child.rawRemap(memory, alignment, new_len, ret_addr) orelse return null;
        self.grow(memory.len, new_len);
        return p;
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        self.child.rawFree(memory, alignment, ret_addr);
        self.live -= memory.len;
    }
};

test "CountingAllocator tracks live and peak bytes through alloc, resize and free" {
    var ca = CountingAllocator.init(std.testing.allocator);
    const a = ca.allocator();
    const x = try a.alloc(u8, 100);
    const y = try a.alloc(u8, 50);
    try std.testing.expectEqual(@as(usize, 150), ca.live);
    a.free(x);
    try std.testing.expectEqual(@as(usize, 50), ca.live);
    try std.testing.expectEqual(@as(usize, 150), ca.peak);
    const z = try a.realloc(y, 400);
    try std.testing.expectEqual(@as(usize, 400), ca.live);
    try std.testing.expectEqual(@as(usize, 400), ca.peak);
    a.free(z);
    try std.testing.expectEqual(@as(usize, 0), ca.live);
    ca.resetPeak();
    try std.testing.expectEqual(@as(usize, 0), ca.peak);
    try std.testing.expectEqual(@as(u64, 0), ca.allocations);
}

test "null profile is inert and a live profile accumulates phase time and calls" {
    begin(null).end(.isel);
    var p = CompileProfile.init(std.testing.io);
    const m = begin(&p);
    var acc: u64 = 0;
    for (0..10_000) |i| acc +%= i *% 2654435761;
    std.mem.doNotOptimizeAway(acc);
    m.end(.regalloc);
    begin(&p).end(.regalloc);
    try std.testing.expectEqual(@as(u32, 2), p.phaseCalls(.regalloc));
    try std.testing.expectEqual(@as(u32, 0), p.phaseCalls(.isel));
    try std.testing.expectEqual(p.phaseNs(.regalloc), p.totalNs());
    var q = CompileProfile.init(std.testing.io);
    q.mir_insts = 7;
    q.add(&p);
    try std.testing.expectEqual(@as(u32, 2), q.phaseCalls(.regalloc));
    try std.testing.expectEqual(@as(u64, 7), q.mir_insts);
}
