const std = @import("std");

pub const AllocId = u32;

pub const PointerVal = struct {
    alloc_id: AllocId = 0,
    offset: u64 = 0,
    addr: u64 = 0,
    has_provenance: bool = false,

    pub const null_ptr: PointerVal = .{};

    pub fn eqlBits(a: PointerVal, b: PointerVal) bool {
        return a.alloc_id == b.alloc_id and a.offset == b.offset and a.addr == b.addr and a.has_provenance == b.has_provenance;
    }
};

pub const FnPtrVal = struct {
    func_idx: u32,

    pub const null_fn: FnPtrVal = .{ .func_idx = std.math.maxInt(u32) };
    const base = 0x8000_0000;

    /// The number that stands for the address of the function; 0 is null.
    pub fn address(self: FnPtrVal) u64 {
        return if (self.func_idx == null_fn.func_idx) 0 else base + @as(u64, self.func_idx) * 16;
    }

    /// The function at `addr`; null for any other number.
    pub fn at(addr: u64) FnPtrVal {
        if (addr < base or (addr - base) % 16 != 0) return null_fn;
        return .{ .func_idx = std.math.cast(u32, (addr - base) / 16) orelse return null_fn };
    }
};

pub const StoredPtrTag = struct {
    len: u8,
    kind: union(enum) {
        data_ptr: PointerVal,
        fn_ptr: FnPtrVal,
    },
};

pub const MemoryViolation = enum {
    null_deref,
    missing_provenance,
    use_after_free,
    out_of_bounds,
    readonly_write,
    misaligned_access,
    uninitialized_read,
    invalid_bool_repr,
    memcpy_overlap,
    incomparable_pointers,
};

pub const AllocKind = enum {
    global,
    stack,
};

pub const Allocation = struct {
    kind: AllocKind,
    readonly: bool,
    alive: bool,
    base_addr: u64,
    alignment: u32,
    bytes: []u8,
    init_mask: []bool,
    ptr_tags: std.AutoHashMapUnmanaged(u64, StoredPtrTag) = .empty,

    pub fn deinit(self: *Allocation, allocator: std.mem.Allocator) void {
        self.ptr_tags.deinit(allocator);
        allocator.free(self.bytes);
        allocator.free(self.init_mask);
    }
};

pub const PtrCmpOp = enum {
    eq,
    ne,
    lt,
    le,
    gt,
    ge,
};

pub const AccessResult = union(enum) {
    ok: ?StoredPtrTag,
    violation: MemoryViolation,
};

pub const VoidAccessResult = union(enum) {
    ok,
    violation: MemoryViolation,
};

pub const CmpResult = union(enum) {
    ok: bool,
    violation: MemoryViolation,
};

fn maskAddress(addr: u64, pointer_bits: u16) u64 {
    if (pointer_bits >= 64) return addr;
    const mask: u64 = (@as(u64, 1) << @intCast(pointer_bits)) - 1;
    return addr & mask;
}

fn alignUpU64(val: u64, alignment: u32) u64 {
    const a: u64 = @max(@as(u64, 1), alignment);
    return (val + (a - 1)) & ~(a - 1);
}

/// Checked abstract memory model tracking allocation lifetimes, provenance, alignment,
/// initialized bytes, and pointer provenance tags.
pub const AbstractMemory = struct {
    allocator: std.mem.Allocator,
    pointer_bits: u16,
    max_memory_bytes: u64,
    total_allocated_bytes: u64 = 0,
    next_addr: u64 = 0x1_0000,
    allocs: std.ArrayList(Allocation) = .empty,

    pub fn init(allocator: std.mem.Allocator, pointer_bits: u16, max_memory_bytes: u64) AbstractMemory {
        return .{
            .allocator = allocator,
            .pointer_bits = pointer_bits,
            .max_memory_bytes = max_memory_bytes,
        };
    }

    pub fn deinit(self: *AbstractMemory) void {
        for (self.allocs.items) |*a| {
            a.deinit(self.allocator);
        }
        self.allocs.deinit(self.allocator);
    }

    pub fn allocObject(
        self: *AbstractMemory,
        kind: AllocKind,
        size: u64,
        alignment: u32,
        readonly: bool,
    ) error{ MemoryLimitExceeded, OutOfMemory }!AllocId {
        if (size > self.max_memory_bytes or self.total_allocated_bytes + size > self.max_memory_bytes) {
            return error.MemoryLimitExceeded;
        }
        if (self.allocs.items.len >= std.math.maxInt(u32) - 1) return error.MemoryLimitExceeded;

        const size_usize = std.math.cast(usize, size) orelse return error.MemoryLimitExceeded;
        const effective_align: u32 = @max(@as(u32, 1), alignment);
        const aligned_base = alignUpU64(self.next_addr, @max(effective_align, 16));
        const base_addr = maskAddress(aligned_base, self.pointer_bits);
        const span_advance = alignUpU64(@max(@as(u64, 1), size), 16) + 16;

        const bytes = try self.allocator.alloc(u8, size_usize);
        errdefer self.allocator.free(bytes);
        @memset(bytes, 0);

        const init_mask = try self.allocator.alloc(bool, size_usize);
        errdefer self.allocator.free(init_mask);
        @memset(init_mask, false);

        try self.allocs.append(self.allocator, .{
            .kind = kind,
            .readonly = readonly,
            .alive = true,
            .base_addr = base_addr,
            .alignment = effective_align,
            .bytes = bytes,
            .init_mask = init_mask,
        });

        self.total_allocated_bytes += size;
        self.next_addr = aligned_base + span_advance;
        return @intCast(self.allocs.items.len); // 1-based AllocId (0 reserved for null)
    }

    pub fn freeStackAlloc(self: *AbstractMemory, id: AllocId) void {
        if (id == 0 or id > self.allocs.items.len) return;
        const alloc = &self.allocs.items[id - 1];
        if (alloc.kind == .stack) {
            alloc.alive = false;
        }
    }

    pub fn pointerFromAlloc(self: *const AbstractMemory, id: AllocId) PointerVal {
        const alloc = &self.allocs.items[id - 1];
        return .{
            .alloc_id = id,
            .offset = 0,
            .addr = alloc.base_addr,
            .has_provenance = true,
        };
    }

    pub fn ptrAdd(self: *const AbstractMemory, ptr: PointerVal, signed_byte_offset: i64) PointerVal {
        const delta_u64: u64 = @bitCast(signed_byte_offset);
        const new_addr = maskAddress(ptr.addr +% delta_u64, self.pointer_bits);

        if (!ptr.has_provenance or ptr.alloc_id == 0 or ptr.alloc_id > self.allocs.items.len) {
            return .{ .alloc_id = 0, .offset = 0, .addr = new_addr, .has_provenance = false };
        }
        const alloc = &self.allocs.items[ptr.alloc_id - 1];
        if (!alloc.alive) {
            return .{ .alloc_id = 0, .offset = 0, .addr = new_addr, .has_provenance = false };
        }

        const new_off: i128 = @as(i128, ptr.offset) + @as(i128, signed_byte_offset);
        if (new_off < 0 or new_off > @as(i128, alloc.bytes.len)) {
            return .{ .alloc_id = 0, .offset = 0, .addr = new_addr, .has_provenance = false };
        }
        const new_off_u64: u64 = @intCast(new_off);
        const expected_addr = maskAddress(alloc.base_addr +% new_off_u64, self.pointer_bits);
        if (expected_addr != new_addr) {
            return .{ .alloc_id = 0, .offset = 0, .addr = new_addr, .has_provenance = false };
        }
        return .{
            .alloc_id = ptr.alloc_id,
            .offset = new_off_u64,
            .addr = new_addr,
            .has_provenance = true,
        };
    }

    pub fn intToPtr(self: *const AbstractMemory, addr: u64) PointerVal {
        return .{
            .alloc_id = 0,
            .offset = 0,
            .addr = maskAddress(addr, self.pointer_bits),
            .has_provenance = false,
        };
    }

    pub fn ptrToInt(self: *const AbstractMemory, ptr: PointerVal) u64 {
        return maskAddress(ptr.addr, self.pointer_bits);
    }

    pub fn ptrCmp(self: *const AbstractMemory, op: PtrCmpOp, a: PointerVal, b: PointerVal) CmpResult {
        switch (op) {
            .eq => return .{ .ok = a.addr == b.addr },
            .ne => return .{ .ok = a.addr != b.addr },
            .lt, .le, .gt, .ge => {
                if (!a.has_provenance or !b.has_provenance or a.alloc_id == 0 or a.alloc_id != b.alloc_id) {
                    return .{ .violation = .incomparable_pointers };
                }
                if (a.alloc_id > self.allocs.items.len or !self.allocs.items[a.alloc_id - 1].alive) {
                    return .{ .violation = .use_after_free };
                }
                return .{
                    .ok = switch (op) {
                        .lt => a.offset < b.offset,
                        .le => a.offset <= b.offset,
                        .gt => a.offset > b.offset,
                        .ge => a.offset >= b.offset,
                        else => unreachable,
                    },
                };
            },
        }
    }

    fn validateRange(
        self: *AbstractMemory,
        ptr: PointerVal,
        len: usize,
        access_align: u32,
        for_write: bool,
    ) union(enum) { ok: *Allocation, violation: MemoryViolation } {
        if (ptr.addr == 0 and !ptr.has_provenance) return .{ .violation = .null_deref };
        if (!ptr.has_provenance or ptr.alloc_id == 0) return .{ .violation = .missing_provenance };
        if (ptr.alloc_id > self.allocs.items.len) return .{ .violation = .missing_provenance };
        const alloc = &self.allocs.items[ptr.alloc_id - 1];
        if (!alloc.alive) return .{ .violation = .use_after_free };
        if (for_write and alloc.readonly) return .{ .violation = .readonly_write };
        const eff_align: u64 = @max(@as(u64, 1), access_align);
        if (ptr.addr % eff_align != 0) return .{ .violation = .misaligned_access };
        const end = std.math.add(u64, ptr.offset, len) catch return .{ .violation = .out_of_bounds };
        if (end > alloc.bytes.len) return .{ .violation = .out_of_bounds };
        return .{ .ok = alloc };
    }

    fn invalidateTagsInRange(self: *AbstractMemory, alloc: *Allocation, start: u64, len: u64) error{OutOfMemory}!void {
        if (len == 0 or alloc.ptr_tags.count() == 0) return;
        const end = start + len;

        var to_remove: std.ArrayList(u64) = .empty;
        defer to_remove.deinit(self.allocator);

        var it = alloc.ptr_tags.iterator();
        while (it.next()) |entry| {
            const t_start = entry.key_ptr.*;
            const t_end = t_start + entry.value_ptr.len;
            if (t_start < end and t_end > start) {
                try to_remove.append(self.allocator, t_start);
            }
        }
        for (to_remove.items) |k| {
            _ = alloc.ptr_tags.remove(k);
        }
    }

    pub fn readBytes(self: *AbstractMemory, ptr: PointerVal, out_buf: []u8, access_align: u32) AccessResult {
        const alloc = switch (self.validateRange(ptr, out_buf.len, access_align, false)) {
            .ok => |a| a,
            .violation => |v| return .{ .violation = v },
        };
        const off: usize = @intCast(ptr.offset);
        for (alloc.init_mask[off .. off + out_buf.len]) |is_init| {
            if (!is_init) return .{ .violation = .uninitialized_read };
        }
        @memcpy(out_buf, alloc.bytes[off .. off + out_buf.len]);

        if (alloc.ptr_tags.get(ptr.offset)) |tag| {
            if (tag.len == out_buf.len) {
                return .{ .ok = tag };
            }
        }
        return .{ .ok = null };
    }

    pub fn writeBytes(
        self: *AbstractMemory,
        ptr: PointerVal,
        data: []const u8,
        access_align: u32,
        tag: ?StoredPtrTag,
    ) error{OutOfMemory}!VoidAccessResult {
        const alloc = switch (self.validateRange(ptr, data.len, access_align, true)) {
            .ok => |a| a,
            .violation => |v| return .{ .violation = v },
        };
        try self.invalidateTagsInRange(alloc, ptr.offset, data.len);

        const off: usize = @intCast(ptr.offset);
        @memcpy(alloc.bytes[off .. off + data.len], data);
        @memset(alloc.init_mask[off .. off + data.len], true);

        if (tag) |t| {
            try alloc.ptr_tags.put(self.allocator, ptr.offset, t);
        }
        return .ok;
    }

    pub fn memset(self: *AbstractMemory, dst: PointerVal, byte: u8, len: u64) error{OutOfMemory}!VoidAccessResult {
        if (len == 0) return .ok;
        const len_usize = std.math.cast(usize, len) orelse return .{ .violation = .out_of_bounds };
        const alloc = switch (self.validateRange(dst, len_usize, 1, true)) {
            .ok => |a| a,
            .violation => |v| return .{ .violation = v },
        };
        try self.invalidateTagsInRange(alloc, dst.offset, len);
        const off: usize = @intCast(dst.offset);
        @memset(alloc.bytes[off .. off + len_usize], byte);
        @memset(alloc.init_mask[off .. off + len_usize], true);
        return .ok;
    }

    pub fn memcpyOrMove(
        self: *AbstractMemory,
        dst: PointerVal,
        src: PointerVal,
        len: u64,
        allow_overlap: bool,
    ) error{OutOfMemory}!VoidAccessResult {
        if (len == 0) return .ok;
        const len_usize = std.math.cast(usize, len) orelse return .{ .violation = .out_of_bounds };

        const src_alloc = switch (self.validateRange(src, len_usize, 1, false)) {
            .ok => |a| a,
            .violation => |v| return .{ .violation = v },
        };
        const src_off: usize = @intCast(src.offset);
        for (src_alloc.init_mask[src_off .. src_off + len_usize]) |is_init| {
            if (!is_init) return .{ .violation = .uninitialized_read };
        }

        const dst_alloc = switch (self.validateRange(dst, len_usize, 1, true)) {
            .ok => |a| a,
            .violation => |v| return .{ .violation = v },
        };

        if (!allow_overlap and dst.alloc_id == src.alloc_id) {
            const d_start = dst.offset;
            const d_end = d_start + len;
            const s_start = src.offset;
            const s_end = s_start + len;
            if (d_start < s_end and d_end > s_start) {
                return .{ .violation = .memcpy_overlap };
            }
        }

        // Snapshot source bytes and complete pointer tags contained inside [src_off, src_off + len).
        const snap_bytes = try self.allocator.dupe(u8, src_alloc.bytes[src_off .. src_off + len_usize]);
        defer self.allocator.free(snap_bytes);

        const RelTag = struct { rel_off: u64, tag: StoredPtrTag };
        var snap_tags: std.ArrayList(RelTag) = .empty;
        defer snap_tags.deinit(self.allocator);

        var it = src_alloc.ptr_tags.iterator();
        while (it.next()) |entry| {
            const t_start = entry.key_ptr.*;
            const t_end = t_start + entry.value_ptr.len;
            if (t_start >= src.offset and t_end <= src.offset + len) {
                try snap_tags.append(self.allocator, .{
                    .rel_off = t_start - src.offset,
                    .tag = entry.value_ptr.*,
                });
            }
        }

        const dst_off: usize = @intCast(dst.offset);
        try self.invalidateTagsInRange(dst_alloc, dst.offset, len);
        @memcpy(dst_alloc.bytes[dst_off .. dst_off + len_usize], snap_bytes);
        @memset(dst_alloc.init_mask[dst_off .. dst_off + len_usize], true);
        for (snap_tags.items) |rt| {
            try dst_alloc.ptr_tags.put(self.allocator, dst.offset + rt.rel_off, rt.tag);
        }
        return .ok;
    }
};

test "abstract memory bounds, initialized bytes, provenance, overlap, and lifetime" {
    var mem = AbstractMemory.init(std.testing.allocator, 64, 1024 * 1024);
    defer mem.deinit();

    const s_id = try mem.allocObject(.stack, 16, 8, false);
    const p = mem.pointerFromAlloc(s_id);

    // Uninitialized read fails.
    var buf: [8]u8 = undefined;
    try std.testing.expectEqual(AccessResult{ .violation = .uninitialized_read }, mem.readBytes(p, &buf, 8));

    // Misaligned access fails.
    const p1 = mem.ptrAdd(p, 1);
    try std.testing.expectEqual(VoidAccessResult{ .violation = .misaligned_access }, try mem.writeBytes(p1, &buf, 4, null));

    // One-past pointer is valid to form/compare, invalid to dereference.
    const one_past = mem.ptrAdd(p, 16);
    try std.testing.expect(one_past.has_provenance);
    try std.testing.expectEqual(CmpResult{ .ok = true }, mem.ptrCmp(.lt, p, one_past));
    try std.testing.expectEqual(AccessResult{ .violation = .out_of_bounds }, mem.readBytes(one_past, buf[0..1], 1));

    // Past-one-past loses provenance.
    const oob = mem.ptrAdd(p, 17);
    try std.testing.expect(!oob.has_provenance);
    try std.testing.expectEqual(AccessResult{ .violation = .missing_provenance }, mem.readBytes(oob, buf[0..1], 1));
    try std.testing.expectEqual(CmpResult{ .violation = .incomparable_pointers }, mem.ptrCmp(.lt, p, oob));

    // Store pointer and verify provenance tag preserved on aligned load & memmove, invalidated on partial overwrite.
    const g_id = try mem.allocObject(.global, 8, 8, true);
    const gp = mem.pointerFromAlloc(g_id);
    const gp_bytes = std.mem.asBytes(&gp.addr);
    try std.testing.expectEqual(VoidAccessResult.ok, try mem.writeBytes(p, gp_bytes, 8, .{ .len = 8, .kind = .{ .data_ptr = gp } }));

    // Memcpy overlap rejected; memmove overlap succeeds and preserves pointer tag.
    const p4 = mem.ptrAdd(p, 4);
    try std.testing.expectEqual(VoidAccessResult{ .violation = .memcpy_overlap }, try mem.memcpyOrMove(p4, p, 8, false));
    try std.testing.expectEqual(VoidAccessResult.ok, try mem.memcpyOrMove(p4, p, 8, true));

    const loaded_moved = mem.readBytes(p4, &buf, 4);
    try std.testing.expect(loaded_moved == .ok);
    try std.testing.expect(loaded_moved.ok != null);
    try std.testing.expect(PointerVal.eqlBits(gp, loaded_moved.ok.?.kind.data_ptr));

    // Partial 1-byte overwrite invalidates pointer tag.
    try std.testing.expectEqual(VoidAccessResult.ok, try mem.writeBytes(p4, &.{0x42}, 1, null));
    const after_partial = mem.readBytes(p4, &buf, 4);
    try std.testing.expectEqual(AccessResult{ .ok = null }, after_partial);

    // Zero-length copy on null is legal.
    try std.testing.expectEqual(VoidAccessResult.ok, try mem.memcpyOrMove(.null_ptr, .null_ptr, 0, false));
    try std.testing.expectEqual(VoidAccessResult.ok, try mem.memset(.null_ptr, 0, 0));

    // Readonly write rejected.
    try std.testing.expectEqual(VoidAccessResult{ .violation = .readonly_write }, try mem.writeBytes(gp, &.{1}, 1, null));

    // Stack free causes use-after-free.
    mem.freeStackAlloc(s_id);
    try std.testing.expectEqual(AccessResult{ .violation = .use_after_free }, mem.readBytes(p, &buf, 1));
}
