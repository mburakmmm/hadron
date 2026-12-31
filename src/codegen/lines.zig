//! M06/R02d: which source line an instruction came from.
//!
//! The emitters record a `Table` per function from the `loc` of the instructions (`MFunction.locs`);
//! `Unit` collects them and writes the sections that debuggers read: DWARF 4 (`.debug_line`,
//! `.debug_info`, `.debug_abbrev`) for ELF and Mach-O, CodeView (`.debug$S`) for COFF. Nothing here
//! has an influence on code.
//!
//! An instruction without a location belongs to the one in front of it in its block; at the start of
//! a block it is of unknown origin (line 0, in CodeView the line that debuggers pass over).
const std = @import("std");
const module_mod = @import("../hir/module.zig");

const Bytes = std.ArrayList(u8);

/// `loc` (`SourceSpan.loc`) holds from the instruction at `at` on.
pub const Row = struct { at: u32, loc: u32 };

pub const Table = struct {
    allocator: std.mem.Allocator,
    rows: std.ArrayList(Row) = .empty,
    /// Behind the prologue in front of the entry block.
    body: u32 = 0,

    pub fn deinit(self: *Table) void {
        self.rows.deinit(self.allocator);
    }

    pub fn set(self: *Table, at: u32, loc: u32) error{OutOfMemory}!void {
        const rows = &self.rows;
        if (rows.items.len > 0 and rows.items[rows.items.len - 1].at == at) rows.items.len -= 1;
        if (rows.items.len > 0 and rows.items[rows.items.len - 1].loc == loc) return;
        try rows.append(self.allocator, .{ .at = at, .loc = loc });
    }

    /// The next instruction, the first of a block or not.
    pub fn inst(self: *Table, at: u32, loc: u32, first: bool) error{OutOfMemory}!void {
        if (loc != 0 or first) try self.set(at, loc);
    }

    /// Whether any of it has a location.
    pub fn known(self: *const Table) bool {
        return for (self.rows.items) |r| {
            if (r.loc != 0) break true;
        } else false;
    }

    pub fn locAt(self: *const Table, at: u32) u32 {
        var lo: usize = 0;
        var hi: usize = self.rows.items.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (self.rows.items[mid].at <= at) lo = mid + 1 else hi = mid;
        }
        return if (lo == 0) 0 else self.rows.items[lo - 1].loc;
    }
};

/// A field that the linker fills in: what `kind` says about `symbol` + `addend`.
pub const Ref = struct {
    section: Section,
    offset: u64,
    kind: enum { address, section_offset, section_index },
    /// Of a function, or null for the start of the section `to`.
    symbol: ?[]const u8 = null,
    to: Section = .abbrev,
};

pub const Section = enum { line, info, abbrev, codeview };

pub const Unit = struct {
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    format: enum { dwarf, codeview },
    line: Bytes = .empty,
    info: Bytes = .empty,
    abbrev: Bytes = .empty,
    codeview: Bytes = .empty,
    refs: std.ArrayList(Ref) = .empty,
    started: bool = false,
    code_size_at: usize = 0,

    pub fn deinit(self: *Unit) void {
        self.line.deinit(self.allocator);
        self.info.deinit(self.allocator);
        self.abbrev.deinit(self.allocator);
        self.codeview.deinit(self.allocator);
        self.refs.deinit(self.allocator);
    }

    /// Position of the file with this number among the declarations.
    fn fileIndex(self: *const Unit, number: u32) u32 {
        for (self.mod.files.items, 0..) |f, i| if (f.number == number) return @intCast(i);
        unreachable; // checked by the parser and the C API
    }

    /// Adds a function of `size` bytes that has the symbol `name`.
    pub fn add(self: *Unit, name: []const u8, func: *const module_mod.Function, t: *const Table, size: u32) error{OutOfMemory}!void {
        if (size == 0) return;
        if (self.format == .codeview) return self.addCodeView(name, func, t, size);
        const gpa = self.allocator;
        if (!self.started) {
            self.started = true;
            try self.startDwarf(name);
        }
        // DW_TAG_subprogram
        const info = &self.info;
        const decl = self.mod.getLoc(func.loc);
        try uleb(info, gpa, if (decl != null) 2 else 3);
        try string(info, gpa, name);
        try self.refs.append(gpa, .{ .section = .info, .offset = info.items.len, .kind = .address, .symbol = name });
        try int(info, gpa, u64, 0);
        try int(info, gpa, u32, size);
        try info.append(gpa, @intFromBool(func.attrs.is_export));
        if (decl) |d| {
            try uleb(info, gpa, self.fileIndex(d.file) + 1);
            try uleb(info, gpa, d.line);
        }

        if (!t.known()) return;
        const line = &self.line;
        try line.appendSlice(gpa, &.{ 0, 9, 2 }); // DW_LNE_set_address
        try self.refs.append(gpa, .{ .section = .line, .offset = line.items.len, .kind = .address, .symbol = name });
        try int(line, gpa, u64, 0);
        var at: u32 = 0;
        var file: u32 = 1;
        var ln: i64 = 1;
        var col: u32 = 0;
        const body = bodyStart(t, func.loc);
        var body_seen = false;
        for (t.rows.items) |r| {
            if (r.at >= size) break;
            const l: module_mod.Loc = self.mod.getLoc(r.loc) orelse .{ .file = 0, .line = 0, .col = 0 };
            if (r.loc != 0 and self.fileIndex(l.file) + 1 != file) {
                file = self.fileIndex(l.file) + 1;
                try line.append(gpa, 4); // DW_LNS_set_file
                try uleb(line, gpa, file);
            }
            if (l.col != col) {
                col = l.col;
                try line.append(gpa, 5); // DW_LNS_set_column
                try uleb(line, gpa, col);
            }
            if (r.at >= body and !body_seen) {
                body_seen = true;
                try line.append(gpa, 10); // DW_LNS_set_prologue_end
            }
            try advance(line, gpa, r.at - at, l.line - ln);
            at = r.at;
            ln = l.line;
        }
        try line.append(gpa, 2); // DW_LNS_advance_pc
        try uleb(line, gpa, size - at);
        try line.appendSlice(gpa, &.{ 0, 1, 1 }); // DW_LNE_end_sequence
    }

    /// Fills in the lengths; `code_size` is that of the code section.
    pub fn finish(self: *Unit, code_size: u64) error{OutOfMemory}!void {
        const gpa = self.allocator;
        if (!self.started) return;
        if (self.format == .codeview) return self.finishCodeView();
        try self.info.append(gpa, 0); // no more functions
        std.mem.writeInt(u64, self.info.items[self.code_size_at..][0..8], code_size, .little);
        for ([_]*Bytes{ &self.info, &self.line }) |b| std.mem.writeInt(u32, b.items[0..4], @intCast(b.items.len - 4), .little);
    }

    const line_base = -5;
    const line_range = 14;
    const opcode_base = 13;

    fn startDwarf(self: *Unit, first: []const u8) !void {
        const gpa = self.allocator;
        // Abbreviations: attribute and form in pairs.
        try self.abbrev.appendSlice(gpa, &.{
            1, 0x11, 1, 0x25, 0x08, 0x13, 0x05, 0x03, 0x08, 0x1b, 0x08, 0x10, 0x17, 0x11, 0x01, 0x12, 0x07, 0, 0, // unit: producer, language, name, directory, lines, start, size
            2, 0x2e, 0, 0x03, 0x08, 0x11, 0x01, 0x12, 0x06, 0x3f, 0x0c, 0x3a, 0x0f, 0x3b, 0x0f, 0, 0, // function: name, start, size, external, file, line
            3, 0x2e, 0, 0x03, 0x08, 0x11, 0x01, 0x12, 0x06, 0x3f, 0x0c, 0, 0, // the same without a place
            0,
        });
        const info = &self.info;
        try int(info, gpa, u32, 0); // length
        try int(info, gpa, u16, 4);
        try self.refs.append(gpa, .{ .section = .info, .offset = info.items.len, .kind = .section_offset, .to = .abbrev });
        try int(info, gpa, u32, 0);
        try info.append(gpa, 8); // bytes per address
        try uleb(info, gpa, 1);
        try string(info, gpa, "Hadron");
        try int(info, gpa, u16, 0x000c); // DW_LANG_C99: functions follow the platform's C ABI
        try string(info, gpa, if (self.mod.files.items.len > 0) self.mod.files.items[0].name else "");
        // Names are as the front end gave them. Apple's linker passes over a unit without a directory.
        try string(info, gpa, ".");
        try self.refs.append(gpa, .{ .section = .info, .offset = info.items.len, .kind = .section_offset, .to = .line });
        try int(info, gpa, u32, 0);
        try self.refs.append(gpa, .{ .section = .info, .offset = info.items.len, .kind = .address, .symbol = first });
        try int(info, gpa, u64, 0);
        self.code_size_at = info.items.len;
        try int(info, gpa, u64, 0);

        const line = &self.line;
        try int(line, gpa, u32, 0); // length
        try int(line, gpa, u16, 4);
        try int(line, gpa, u32, 0); // length of the rest of the header
        try line.appendSlice(gpa, &.{ 1, 1, 1, @bitCast(@as(i8, line_base)), line_range, opcode_base, 0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1 });
        try line.append(gpa, 0); // no directories
        for (self.mod.files.items) |f| {
            try string(line, gpa, f.name);
            try line.appendSlice(gpa, &.{ 0, 0, 0 }); // directory, time, size
        }
        try line.append(gpa, 0);
        std.mem.writeInt(u32, line.items[6..10], @intCast(line.items.len - 10), .little);
    }

    fn advance(line: *Bytes, gpa: std.mem.Allocator, by: u32, ln: i64) !void {
        var d = ln;
        if (d < line_base or d >= line_base + line_range) {
            try line.append(gpa, 3); // DW_LNS_advance_line
            try sleb(line, gpa, d);
            d = 0;
        }
        const op = @as(u64, @intCast(d - line_base)) + @as(u64, line_range) * by + opcode_base;
        if (op <= 255) return line.append(gpa, @intCast(op));
        try line.append(gpa, 2); // DW_LNS_advance_pc
        try uleb(line, gpa, by);
        try line.append(gpa, @intCast(d - line_base + opcode_base));
    }

    // CodeView

    const hidden_line = 0xfe_efee;

    fn addCodeView(self: *Unit, name: []const u8, func: *const module_mod.Function, t: *const Table, size: u32) !void {
        const gpa = self.allocator;
        const out = &self.codeview;
        if (!self.started) {
            self.started = true;
            try int(out, gpa, u32, 4); // CV_SIGNATURE_C13
            const at = try begin(out, gpa, 0xf1);
            const rec = try beginRecord(out, gpa, 0x113c); // S_COMPILE3
            try int(out, gpa, u32, 0); // C
            try int(out, gpa, u16, 0xd0); // x64
            for (0..8) |_| try int(out, gpa, u16, 0); // versions
            try string(out, gpa, "Hadron");
            endRecord(out, rec);
            try end(out, gpa, at);
        }
        const syms = try begin(out, gpa, 0xf1); // DEBUG_S_SYMBOLS
        const proc = try beginRecord(out, gpa, if (func.attrs.is_export) 0x1110 else 0x110f); // S_GPROC32, S_LPROC32
        for ([_]u32{ 0, 0, 0, size, bodyStart(t, func.loc), size, 0 }) |x| try int(out, gpa, u32, x);
        try self.place(name);
        try out.append(gpa, 0);
        // A record has at most 64 KiB.
        try string(out, gpa, name[0..@min(name.len, 0xff00)]);
        endRecord(out, proc);
        endRecord(out, try beginRecord(out, gpa, 0x0006)); // S_END
        try end(out, gpa, syms);

        if (!t.known()) return;
        const sub = try begin(out, gpa, 0xf2); // DEBUG_S_LINES
        try self.place(name);
        try int(out, gpa, u16, 1); // with columns
        try int(out, gpa, u32, size);
        var rows = t.rows.items;
        while (rows.len > 0 and rows[rows.len - 1].at >= size) rows.len -= 1;
        var file: ?u32 = null;
        for (rows) |r| if (self.mod.getLoc(r.loc)) |l| {
            file = l.file;
            break;
        };
        // One block per run of rows of a file; rows of unknown origin join the run.
        while (rows.len > 0) {
            var n: usize = 0;
            var next: ?u32 = file;
            while (n < rows.len) : (n += 1) if (self.mod.getLoc(rows[n].loc)) |l| if (l.file != file.?) {
                next = l.file;
                break;
            };
            try int(out, gpa, u32, 8 * (if (file) |f| self.fileIndex(f) else 0)); // in the checksums
            try int(out, gpa, u32, @intCast(n));
            try int(out, gpa, u32, @intCast(12 + 12 * n));
            for (rows[0..n]) |r| {
                try int(out, gpa, u32, r.at);
                try int(out, gpa, u32, (if (self.mod.getLoc(r.loc)) |l| l.line else hidden_line) | 1 << 31);
            }
            for (rows[0..n]) |r| {
                try int(out, gpa, u16, if (self.mod.getLoc(r.loc)) |l| @intCast(l.col) else 0);
                try int(out, gpa, u16, 0);
            }
            rows = rows[n..];
            file = next;
        }
        try end(out, gpa, sub);
    }

    fn finishCodeView(self: *Unit) !void {
        const gpa = self.allocator;
        const out = &self.codeview;
        const sums = try begin(out, gpa, 0xf4); // DEBUG_S_FILECHKSMS
        var at: u32 = 1;
        for (self.mod.files.items) |f| {
            try int(out, gpa, u32, at);
            try int(out, gpa, u32, 0); // no checksum
            at += @intCast(f.name.len + 1);
        }
        try end(out, gpa, sums);
        const names = try begin(out, gpa, 0xf3); // DEBUG_S_STRINGTABLE
        try out.append(gpa, 0);
        for (self.mod.files.items) |f| try string(out, gpa, f.name);
        try end(out, gpa, names);
    }

    /// Offset of the function in its section, and which section.
    fn place(self: *Unit, name: []const u8) !void {
        const out = &self.codeview;
        try self.refs.append(self.allocator, .{ .section = .codeview, .offset = out.items.len, .kind = .section_offset, .symbol = name });
        try self.refs.append(self.allocator, .{ .section = .codeview, .offset = out.items.len + 4, .kind = .section_index, .symbol = name });
        try out.appendNTimes(self.allocator, 0, 6);
    }

    fn begin(out: *Bytes, gpa: std.mem.Allocator, kind: u32) !usize {
        try int(out, gpa, u32, kind);
        try int(out, gpa, u32, 0);
        return out.items.len;
    }

    fn end(out: *Bytes, gpa: std.mem.Allocator, at: usize) !void {
        std.mem.writeInt(u32, out.items[at - 4 ..][0..4], @intCast(out.items.len - at), .little);
        while (out.items.len % 4 != 0) try out.append(gpa, 0);
    }

    fn beginRecord(out: *Bytes, gpa: std.mem.Allocator, kind: u16) !usize {
        try int(out, gpa, u16, 0);
        const at = out.items.len;
        try int(out, gpa, u16, kind);
        return at;
    }

    fn endRecord(out: *Bytes, at: usize) void {
        std.mem.writeInt(u16, out.items[at - 2 ..][0..2], @intCast(out.items.len - at), .little);
    }
};

/// The first instruction of the body: arguments move to their places under the line of the function.
fn bodyStart(t: *const Table, func_loc: u32) u32 {
    for (t.rows.items) |r| if (r.at >= t.body and r.loc != 0 and r.loc != func_loc) return r.at;
    return t.body;
}

fn int(out: *Bytes, gpa: std.mem.Allocator, comptime T: type, v: T) !void {
    var b: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &b, v, .little);
    try out.appendSlice(gpa, &b);
}

fn string(out: *Bytes, gpa: std.mem.Allocator, s: []const u8) !void {
    try out.appendSlice(gpa, s);
    try out.append(gpa, 0);
}

fn uleb(out: *Bytes, gpa: std.mem.Allocator, v: u64) !void {
    var x = v;
    while (x >= 0x80) : (x >>= 7) try out.append(gpa, @as(u8, @truncate(x)) | 0x80);
    try out.append(gpa, @intCast(x));
}

fn sleb(out: *Bytes, gpa: std.mem.Allocator, v: i64) !void {
    var x = v;
    while (x < -64 or x > 63) : (x >>= 7) try out.append(gpa, @as(u8, @truncate(@as(u64, @bitCast(x)))) | 0x80);
    try out.append(gpa, @as(u8, @truncate(@as(u64, @bitCast(x)))) & 0x7f);
}
