//! M06/R02c: how to leave a function from any of its instructions.
//!
//! The emitters record a `Table` while they write a function: where the frame of the caller begins
//! (the CFA, the stack pointer in front of the call) and which registers are saved. The encoders turn
//! it into the tables of the platforms: DWARF call frame information (ELF, and Mach-O for what the
//! compact form cannot say), Mach-O compact unwind entries, and `UNWIND_INFO` of 64-bit Windows.
const std = @import("std");
const target_mod = @import("../target/target.zig");

const Bytes = std.ArrayList(u8);

/// First number of the floating-point and vector registers; general registers have their hardware numbers.
pub const fp_base = 64;
const arm_sp = 31;
const x86_rsp = 4;
pub const x86_rbp = 5;

/// `reg` of the caller lies at CFA - `off`.
pub const Save = struct { reg: u8, off: u32 };

/// The CFA is register `base` + `off`; the first `saves` of `Table.saves` are stored.
pub const State = struct {
    base: u8,
    off: u32,
    saves: u8 = 0,

    pub fn eql(a: State, b: State) bool {
        return a.base == b.base and a.off == b.off and a.saves == b.saves;
    }
};

/// `state` holds from the instruction at `at` on.
pub const Row = struct { at: u32, state: State };

pub const Table = struct {
    allocator: std.mem.Allocator,
    arch: target_mod.Arch,
    /// Behind the call, and behind the prologue.
    initial: State,
    framed: State,
    saves: [32]Save = undefined,
    n_saves: u8 = 0,
    prologue_at: u32 = 0,
    /// Not on Windows, whose tables cannot say that code behind the prologue pushes (`movImm8Stack`).
    body_pushes: bool = false,
    rows: std.ArrayList(Row) = .empty,

    pub fn init(allocator: std.mem.Allocator, arch: target_mod.Arch) Table {
        const s: State = switch (arch) {
            .aarch64 => .{ .base = arm_sp, .off = 0 },
            .x86_64 => .{ .base = x86_rsp, .off = 8 },
        };
        return .{ .allocator = allocator, .arch = arch, .initial = s, .framed = s };
    }

    pub fn deinit(self: *Table) void {
        self.rows.deinit(self.allocator);
    }

    pub fn addSave(self: *Table, reg: u8, off: u32) void {
        self.saves[self.n_saves] = .{ .reg = reg, .off = off };
        self.n_saves += 1;
    }

    pub fn last(self: *const Table) State {
        return if (self.rows.items.len > 0) self.rows.items[self.rows.items.len - 1].state else self.initial;
    }

    pub fn set(self: *Table, at: u32, state: State) error{OutOfMemory}!void {
        if (self.last().eql(state)) return;
        const n = self.rows.items.len;
        if (n > 0 and self.rows.items[n - 1].at == at) {
            self.rows.items[n - 1].state = state;
        } else try self.rows.append(self.allocator, .{ .at = at, .state = state });
    }

    /// The stack pointer, base of the CFA, moved down by `by` bytes.
    pub fn grow(self: *Table, at: u32, by: i64) error{OutOfMemory}!void {
        var s = self.last();
        s.off = @intCast(s.off + by);
        try self.set(at, s);
    }

    /// What holds at the instruction at `at`.
    pub fn stateAt(self: *const Table, at: u32) State {
        var lo: usize = 0;
        var hi: usize = self.rows.items.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (self.rows.items[mid].at <= at) lo = mid + 1 else hi = mid;
        }
        return if (lo == 0) self.initial else self.rows.items[lo - 1].state;
    }
};

fn put(out: *Bytes, gpa: std.mem.Allocator, comptime T: type, v: T) !void {
    var b: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &b, v, .little);
    try out.appendSlice(gpa, &b);
}

fn uleb(out: *Bytes, gpa: std.mem.Allocator, value: u32) !void {
    var v = value;
    while (v >= 0x80) : (v >>= 7) try out.append(gpa, @as(u8, @truncate(v)) | 0x80);
    try out.append(gpa, @intCast(v));
}

fn dwarfReg(arch: target_mod.Arch, reg: u8) u8 {
    // x86-64 numbers rax, rdx, rcx, rbx, rsi, rdi, rbp, rsp.
    return if (arch == .x86_64 and reg < 8) ([_]u8{ 0, 2, 1, 3, 7, 6, 4, 5 })[reg] else reg;
}

fn dwarfDelta(out: *Bytes, gpa: std.mem.Allocator, t: *const Table, from: State, to: State) !void {
    if (from.base != to.base) {
        if (from.off == to.off) {
            try out.appendSlice(gpa, &.{ 0x0d, dwarfReg(t.arch, to.base) }); // DW_CFA_def_cfa_register
        } else {
            try out.appendSlice(gpa, &.{ 0x0c, dwarfReg(t.arch, to.base) }); // DW_CFA_def_cfa
            try uleb(out, gpa, to.off);
        }
    } else if (from.off != to.off) {
        try out.append(gpa, 0x0e); // DW_CFA_def_cfa_offset
        try uleb(out, gpa, to.off);
    }
    const saved = to.saves > from.saves;
    for (t.saves[@min(from.saves, to.saves)..@max(from.saves, to.saves)]) |s| {
        const r = dwarfReg(t.arch, s.reg);
        if (r < 64) {
            try out.append(gpa, @as(u8, if (saved) 0x80 else 0xc0) | r); // DW_CFA_offset, DW_CFA_restore
        } else try out.appendSlice(gpa, &.{ if (saved) 0x05 else 0x06, r }); // the same, extended
        if (saved) try uleb(out, gpa, s.off / 8);
    }
}

fn dwarfOps(out: *Bytes, gpa: std.mem.Allocator, t: *const Table) !void {
    const unit: u32 = if (t.arch == .aarch64) 4 else 1;
    const rows = t.rows.items;
    var state = t.initial;
    var at: u32 = 0;
    // The row that `DW_CFA_restore_state` makes: behind an epilogue in the middle of the function the
    // state of before holds again.
    var again: ?usize = null;
    for (rows, 0..) |row, i| {
        if (again == null and !state.eql(t.initial)) {
            for (rows[i + 1 ..][0..@min(24, rows.len - i - 1)], i + 1..) |later, j| if (later.state.eql(state)) {
                try out.append(gpa, 0x0a); // DW_CFA_remember_state
                again = j;
                break;
            };
        }
        const d = (row.at - at) / unit;
        if (d == 0) {} else if (d < 64) {
            try out.append(gpa, 0x40 | @as(u8, @intCast(d))); // DW_CFA_advance_loc, _loc1, _loc2, _loc4
        } else if (d < 0x100) {
            try out.appendSlice(gpa, &.{ 0x02, @intCast(d) });
        } else if (d < 0x10000) {
            try out.append(gpa, 0x03);
            try put(out, gpa, u16, @intCast(d));
        } else {
            try out.append(gpa, 0x04);
            try put(out, gpa, u32, d);
        }
        if (again == i) {
            try out.append(gpa, 0x0b); // DW_CFA_restore_state
            again = null;
        } else try dwarfDelta(out, gpa, t, state, row.state);
        state = row.state;
        at = row.at;
    }
}

fn dwarfEnd(out: *Bytes, gpa: std.mem.Allocator, start: usize) !void {
    while ((out.items.len - start) % 8 != 0) try out.append(gpa, 0); // DW_CFA_nop
    std.mem.writeInt(u32, out.items[start..][0..4], @intCast(out.items.len - start - 4), .little);
}

/// Appends the description of a function of `size` bytes to `.eh_frame` (behind the common entry, which
/// the first function brings) and returns the offset of the field that takes the distance to its start:
/// 4 bytes, or with `wide` 8.
pub fn dwarf(out: *Bytes, gpa: std.mem.Allocator, t: *const Table, size: u32, wide: bool) !u32 {
    if (out.items.len == 0) {
        const arm = t.arch == .aarch64;
        try out.appendNTimes(gpa, 0, 8); // length; identifier 0: a common entry
        try out.appendSlice(gpa, "\x01zR\x00"); // version; the augmentation says how addresses are written
        try out.appendSlice(gpa, &.{ if (arm) 4 else 1, 0x78, if (arm) 30 else 16 }); // units of code and data (-8); return address
        try out.appendSlice(gpa, &.{ 1, if (wide) 0x10 else 0x1b }); // relative to the field, 8 bytes or signed 4
        try out.appendSlice(gpa, &.{ 0x0c, if (arm) 31 else 7, @intCast(t.initial.off) });
        if (!arm) try out.appendSlice(gpa, &.{ 0x90, 1 }); // the return address is at CFA - 8
        try dwarfEnd(out, gpa, 0);
    }
    const start = out.items.len;
    try put(out, gpa, u32, 0);
    try put(out, gpa, u32, std.math.cast(u32, start + 4) orelse return error.LayoutOverflow); // back to the common entry
    const field: u32 = @intCast(out.items.len);
    try out.appendNTimes(gpa, 0, if (wide) 8 else 4);
    if (wide) try put(out, gpa, u64, size) else try put(out, gpa, u32, size);
    try out.append(gpa, 0);
    try dwarfOps(out, gpa, t);
    try dwarfEnd(out, gpa, start);
    return field;
}

pub const compact_dwarf: u32 = 0x0300_0000;

/// Mach-O ARM64: the compact encoding, or `compact_dwarf`. Its frames keep saved registers in another
/// order than ours, so it only takes functions that save none but the frame record.
pub fn compact(t: *const Table) u32 {
    if (t.framed.eql(t.initial)) return 0x0200_0000; // no frame, return address in x30
    if (t.framed.saves != 2) return compact_dwarf;
    return 0x0400_0000; // x29 points to the frame record
}

/// Where a Windows function table entry goes: code [start, end), and its `UNWIND_INFO`.
pub const Range = struct { start: u32, end: u32, info: u32 };

/// Appends the `UNWIND_INFO` of the parts of the function that have a frame; code without one needs none.
/// The first range holds the prologue, the others refer to it: their `info` + 4 takes a copy of its entry.
pub fn windows(xdata: *Bytes, ranges: *std.ArrayList(Range), gpa: std.mem.Allocator, t: *const Table, size: u32) !void {
    if (t.framed.eql(t.initial)) return;
    try ranges.append(gpa, .{ .start = t.prologue_at, .end = size, .info = @intCast(xdata.items.len) });
    // The prologue, last operation first.
    var codes: [64]u16 = undefined;
    var n: usize = codes.len;
    var state = t.initial;
    const first = for (t.rows.items, 0..) |r, i| {
        if (r.at > t.prologue_at) break i;
    } else return error.LayoutOverflow;
    var i = first;
    while (!state.eql(t.framed)) : (i += 1) {
        const next = t.rows.items[i].state;
        const at = std.math.cast(u8, t.rows.items[i].at - t.prologue_at) orelse return error.LayoutOverflow;
        const grown = next.off - state.off;
        var op: u16 = undefined;
        if (next.saves > state.saves) {
            const s = t.saves[state.saves];
            if (s.reg < fp_base) {
                op = @as(u16, s.reg) << 4; // UWOP_PUSH_NONVOL
            } else {
                const from_sp = next.off - s.off;
                if (from_sp % 16 == 0 and from_sp / 16 <= 0xffff) {
                    n -= 1;
                    codes[n] = @intCast(from_sp / 16);
                    op = 8; // UWOP_SAVE_XMM128
                } else {
                    n -= 2;
                    codes[n] = @truncate(from_sp);
                    codes[n + 1] = @intCast(from_sp >> 16);
                    op = 9; // UWOP_SAVE_XMM128_FAR
                }
                op |= @as(u16, s.reg - fp_base) << 4;
            }
        } else if (grown <= 128) {
            op = 2 | @as(u16, @intCast(grown / 8 - 1)) << 4; // UWOP_ALLOC_SMALL
        } else if (grown / 8 <= 0xffff) {
            n -= 1;
            codes[n] = @intCast(grown / 8);
            op = 1; // UWOP_ALLOC_LARGE
        } else {
            n -= 2;
            codes[n] = @truncate(grown);
            codes[n + 1] = @intCast(grown >> 16);
            op = 1 | 1 << 4;
        }
        n -= 1;
        codes[n] = op << 8 | at;
        state = next;
    }
    const count: u8 = @intCast(codes.len - n);
    try xdata.appendSlice(gpa, &.{ 1, @intCast(t.rows.items[i - 1].at - t.prologue_at), count, 0 });
    for (codes[n..]) |c| try put(xdata, gpa, u16, c);
    if (count % 2 != 0) try put(xdata, gpa, u16, 0);

    // Parts without a frame split the function.
    var open = false;
    var start: u32 = 0;
    for (t.rows.items, 0..) |r, k| {
        const has = !r.state.eql(t.initial);
        if (k >= first and k < i) {
            open = true;
            continue;
        }
        if (has and !open) start = r.at;
        if (!has and open) {
            if (start == 0) ranges.items[ranges.items.len - 1].end = r.at else try part(xdata, ranges, gpa, start, r.at);
            start = 0;
        }
        open = has;
    }
    if (open and start != 0) try part(xdata, ranges, gpa, start, size);
}

fn part(xdata: *Bytes, ranges: *std.ArrayList(Range), gpa: std.mem.Allocator, start: u32, end: u32) !void {
    try ranges.append(gpa, .{ .start = start, .end = end, .info = @intCast(xdata.items.len) });
    try xdata.appendSlice(gpa, &.{ 1 | 4 << 3, 0, 0, 0 }); // UNW_FLAG_CHAININFO
    try xdata.appendNTimes(gpa, 0, 12);
}

test "M06/R02c DWARF: prologue, an epilogue in the middle, the end" {
    const gpa = std.testing.allocator;
    var t: Table = .init(gpa, .aarch64);
    defer t.deinit();
    t.addSave(29, 16);
    t.addSave(30, 8);
    t.addSave(fp_base + 8, 24);
    t.framed = .{ .base = 31, .off = 32, .saves = 3 };
    try t.grow(4, 32);
    try t.set(12, t.framed);
    try t.set(400, t.initial); // `ret` of an early exit
    try t.set(404, t.framed);
    try std.testing.expect(t.stateAt(3).eql(t.initial));
    try std.testing.expect(t.stateAt(402).eql(t.initial));
    try std.testing.expect(t.stateAt(9000).eql(t.framed));
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    const at = try dwarf(&out, gpa, &t, 480, false);
    try std.testing.expectEqualSlices(u8, &.{
        20, 0, 0, 0, 0, 0, 0, 0, 1, 'z', 'R', 0, 4, 0x78, 30, 1, 0x1b, 0x0c, 31, 0, 0, 0, 0, 0, // common entry
        36, 0, 0, 0, 28, 0, 0, 0, 0, 0, 0, 0, 0xe0, 1, 0, 0, 0, // length, back, start (relocated), size
        0x41, 0x0e, 32, // sp is down
        0x42, 0x9d, 2, 0x9e, 1, 0x05, 72, 3, // x29, x30 and d8 are stored
        0x0a, 0x02, 97, 0x0e, 0, 0xdd, 0xde, 0x06, 72, // remember; the caller's frame again
        0x41, 0x0b, // restore the remembered state
        0,
    }, out.items);
    try std.testing.expectEqual(@as(u32, 32), at);
    try std.testing.expectEqual(compact_dwarf, compact(&t));
    // The second function shares the common entry.
    _ = try dwarf(&out, gpa, &t, 480, false);
    try std.testing.expectEqual(@as(u32, 68), std.mem.readInt(u32, out.items[68..][0..4], .little));
}

test "M06/R02c Windows: codes of a late prologue, and a second part with a frame" {
    const gpa = std.testing.allocator;
    var t: Table = .init(gpa, .x86_64);
    defer t.deinit();
    t.addSave(x86_rbp, 16);
    t.addSave(3, 24);
    t.addSave(fp_base + 6, 56); // rsp + 0x208, not a multiple of 16
    t.framed = .{ .base = x86_rsp, .off = 24 + 0x228, .saves = 3 };
    t.prologue_at = 5;
    try t.set(6, .{ .base = 4, .off = 16, .saves = 1 });
    try t.set(10, .{ .base = 4, .off = 24, .saves = 2 });
    try t.set(17, .{ .base = 4, .off = 24 + 0x228, .saves = 2 });
    try t.set(23, t.framed);
    try t.set(60, t.initial);
    try t.set(70, t.framed);
    var xdata: std.ArrayList(u8) = .empty;
    defer xdata.deinit(gpa);
    var ranges: std.ArrayList(Range) = .empty;
    defer ranges.deinit(gpa);
    try windows(&xdata, &ranges, gpa, &t, 90);
    try std.testing.expectEqualSlices(Range, &.{ .{ .start = 5, .end = 60, .info = 0 }, .{ .start = 70, .end = 90, .info = 20 } }, ranges.items);
    try std.testing.expectEqualSlices(u8, &.{
        1, 18, 7, 0, // version, size of the prologue, codes, no frame register
        18, 0x69, 0x08, 0x02, 0, 0, // xmm6 at rsp + 0x208
        12, 0x01, 0x45, 0, // 0x228 bytes
        5, 0x30, // rbx
        1, 0x50, // rbp
        0, 0, // filler
        0x21, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // refers to the first part
    }, xdata.items);
}
