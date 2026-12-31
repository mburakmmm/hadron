const std = @import("std");
const ids = @import("../core/ids.zig");
const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const types = @import("types.zig");
const opcodes = @import("opcodes.zig");
const module_mod = @import("module.zig");
const lexer_mod = @import("lexer.zig");

pub const ParseError = module_mod.ModuleError || error{
    SyntaxError,
    UnsupportedVersion,
    UnsupportedCapability,
    DuplicateSymbol,
    UndefinedSymbol,
    UnknownOpcode,
    OutOfMemory,
};

const PendingRefKind = enum {
    rich_operand,
    edge_arg,
};

const PendingValueRef = struct {
    kind: PendingRefKind,
    pool_index: u32,
    name: []const u8,
    span: diag.SourceSpan,
};

/// Source position of a block label (`name:` or `name(params):`) in the current function body.
const BlockHeader = struct {
    name: []const u8,
    span: diag.SourceSpan,
    /// False while a `name(` candidate waits for its `)`; candidates that turn out not to be
    /// labels are removed before the list is used.
    confirmed: bool,
};

const Parser = struct {
    ctx: *context.Context,
    mod: *module_mod.Module,
    diags: *diag.DiagnosticBag,
    /// Tokens are produced on demand; `cur` and `ahead` are the only ones kept.
    lex: lexer_mod.Lexer,
    cur: lexer_mod.Token,
    ahead: lexer_mod.Token,
    /// First malformed token met so far. It outranks every other error (see `lexicalError`).
    first_invalid: ?lexer_mod.Token = null,
    /// Block labels of the function body being parsed, in source order; `next_header` is the first
    /// one not behind `cur`.
    headers: std.ArrayList(BlockHeader) = .empty,
    next_header: usize = 0,
    open_parens: std.ArrayList(?u32) = .empty,
    /// List buffers reused from function to function; finished functions get exact-size copies.
    scratch: module_mod.FunctionBuffers = .{},
    depth: u32 = 0,
    cur_func_name: ?[]const u8 = null,
    cur_block_name: ?[]const u8 = null,
    /// `loc` of the instruction at hand, and the file of the function's own.
    inst_loc: u32 = 0,
    func_file: ?u32 = null,
    /// First file a `loc` named before its declaration; the end of the module decides.
    unknown_file: ?struct { number: u32, span: diag.SourceSpan } = null,

    fn init(ctx: *context.Context, mod: *module_mod.Module, diags: *diag.DiagnosticBag, source: []const u8) Parser {
        var self: Parser = .{
            .ctx = ctx,
            .mod = mod,
            .diags = diags,
            .lex = lexer_mod.Lexer.init(source),
            .cur = undefined,
            .ahead = undefined,
        };
        self.cur = self.lexNext();
        self.ahead = if (self.cur.kind == .eof) self.cur else self.lexNext();
        return self;
    }

    fn deinit(self: *Parser) void {
        self.headers.deinit(self.ctx.allocator);
        self.open_parens.deinit(self.ctx.allocator);
        self.scratch.deinit(self.ctx.allocator);
    }

    fn lexNext(self: *Parser) lexer_mod.Token {
        const tok = self.lex.next();
        if (tok.kind == .invalid and self.first_invalid == null) self.first_invalid = tok;
        return tok;
    }

    fn peek(self: *const Parser) lexer_mod.Token {
        return self.cur;
    }

    /// The token after `peek()` (`eof` repeats).
    fn peekNext(self: *const Parser) lexer_mod.Token {
        return self.ahead;
    }

    fn advance(self: *Parser) lexer_mod.Token {
        const tok = self.cur;
        self.cur = self.ahead;
        if (self.ahead.kind != .eof) self.ahead = self.lexNext();
        return tok;
    }

    /// A malformed token anywhere in the source is reported instead of any other error, however
    /// early that error is. Scans the rest of the source, so it runs only once parsing has failed.
    fn lexicalError(self: *Parser) ?lexer_mod.Token {
        while (self.first_invalid == null) {
            if (self.lexNext().kind == .eof) return null;
        }
        return self.first_invalid;
    }

    fn reportInvalid(self: *Parser, tok: lexer_mod.Token) ParseError {
        self.diags.addError("HIR-E005", tok.span, "invalid token '{s}'", .{tok.lexeme}) catch return error.OutOfMemory;
        return error.SyntaxError;
    }

    fn fail(self: *Parser, code: []const u8, err: ParseError, span: ?diag.SourceSpan, comptime fmt: []const u8, args: anytype) ParseError {
        // Reported by `parse`, once, whatever `err` is.
        if (self.lexicalError() != null) return err;
        self.diags.add(code, .@"error", span, self.cur_func_name, self.cur_block_name, fmt, args) catch return error.OutOfMemory;
        return err;
    }

    fn enterNesting(self: *Parser, span: diag.SourceSpan) ParseError!void {
        if (self.depth >= self.ctx.limits.max_nesting_depth) {
            return self.fail("HIR-E010", error.ResourceLimitExceeded, span, limit_text, .{ "max_nesting_depth", self.ctx.limits.max_nesting_depth });
        }
        self.depth += 1;
    }

    fn leaveNesting(self: *Parser) void {
        std.debug.assert(self.depth > 0);
        self.depth -= 1;
    }

    fn expect(self: *Parser, kind: lexer_mod.TokenKind, what: []const u8) ParseError!lexer_mod.Token {
        const tok = self.peek();
        if (tok.kind != kind) {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected {s}, found '{s}'", .{ what, tok.lexeme });
        }
        return self.advance();
    }

    fn expectKeyword(self: *Parser, kw: []const u8) ParseError!lexer_mod.Token {
        const tok = self.peek();
        if (tok.kind != .ident or !std.mem.eql(u8, tok.lexeme, kw)) {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected '{s}', found '{s}'", .{ kw, tok.lexeme });
        }
        return self.advance();
    }

    fn parseIntLiteral(self: *Parser, tok: lexer_mod.Token) ParseError!i128 {
        if (tok.kind != .int_lit) {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected integer literal, found '{s}'", .{tok.lexeme});
        }
        return std.fmt.parseInt(i128, tok.lexeme, 0) catch {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "integer literal out of range: '{s}'", .{tok.lexeme});
        };
    }

    fn parseU32Literal(self: *Parser, tok: lexer_mod.Token) ParseError!u32 {
        const val = try self.parseIntLiteral(tok);
        if (val < 0 or val > std.math.maxInt(u32)) {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected u32 literal, found '{s}'", .{tok.lexeme});
        }
        return @intCast(val);
    }

    fn parseU64Literal(self: *Parser, tok: lexer_mod.Token) ParseError!u64 {
        const val = try self.parseIntLiteral(tok);
        if (val < 0 or val > std.math.maxInt(u64)) {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected u64 literal, found '{s}'", .{tok.lexeme});
        }
        return @intCast(val);
    }

    fn parseHeader(self: *Parser) ParseError!void {
        _ = try self.expectKeyword("hir");
        const ver_tok = self.peek();
        if (ver_tok.kind != .float_lit) {
            return self.fail("HIR-E003", error.UnsupportedVersion, ver_tok.span, "expected HIR version MAJOR.MINOR, found '{s}'", .{ver_tok.lexeme});
        }
        _ = self.advance();

        const dot_idx = std.mem.indexOfScalar(u8, ver_tok.lexeme, '.') orelse {
            return self.fail("HIR-E003", error.UnsupportedVersion, ver_tok.span, "invalid HIR version '{s}'", .{ver_tok.lexeme});
        };
        if (std.mem.indexOfAny(u8, ver_tok.lexeme, "eE+-") != null) {
            return self.fail("HIR-E003", error.UnsupportedVersion, ver_tok.span, "invalid HIR version '{s}'", .{ver_tok.lexeme});
        }
        const major = std.fmt.parseInt(u16, ver_tok.lexeme[0..dot_idx], 10) catch {
            return self.fail("HIR-E003", error.UnsupportedVersion, ver_tok.span, "invalid HIR major version in '{s}'", .{ver_tok.lexeme});
        };
        const minor = std.fmt.parseInt(u16, ver_tok.lexeme[dot_idx + 1 ..], 10) catch {
            return self.fail("HIR-E003", error.UnsupportedVersion, ver_tok.span, "invalid HIR minor version in '{s}'", .{ver_tok.lexeme});
        };
        if (major != 0 or minor != 1) {
            return self.fail("HIR-E003", error.UnsupportedVersion, ver_tok.span, "unsupported HIR version {d}.{d} (only 0.1 supported)", .{ major, minor });
        }

        _ = try self.expectKeyword("module");
        const mod_tok = try self.expect(.global_id, "@module_name");

        if (self.peek().kind == .ident and std.mem.eql(u8, self.peek().lexeme, "requires")) {
            _ = self.advance();
            const lb = try self.expect(.l_bracket, "'['");
            try self.enterNesting(lb.span);
            defer self.leaveNesting();

            if (self.peek().kind != .r_bracket) {
                while (true) {
                    const feat = try self.expect(.ident, "capability name");
                    if (std.mem.eql(u8, feat.lexeme, "core")) {
                        // always enabled
                    } else if (std.mem.eql(u8, feat.lexeme, "simd")) {
                        self.mod.requires_simd = true;
                    } else if (std.mem.eql(u8, feat.lexeme, "atomics")) {
                        self.mod.requires_atomics = true;
                    } else {
                        return self.fail("HIR-E004", error.UnsupportedCapability, feat.span, "unsupported required extension '{s}'", .{feat.lexeme});
                    }
                    if (self.peek().kind == .comma) {
                        _ = self.advance();
                    } else break;
                }
            }
            _ = try self.expect(.r_bracket, "']'");
        }

        var triple: ?[]const u8 = null;
        if (self.peek().kind == .ident and std.mem.eql(u8, self.peek().lexeme, "target")) {
            _ = self.advance();
            const str_tok = try self.expect(.string_lit, "target triple string");
            triple = str_tok.lexeme;
        }

        try self.mod.setHeader(major, minor, mod_tok.lexeme, triple);
    }

    fn parseType(self: *Parser, allow_void: bool) ParseError!ids.TypeId {
        const tok = self.peek();
        if (tok.kind == .global_id) {
            _ = self.advance();
            if (self.mod.findTypeAlias(tok.lexeme)) |alias_ty| {
                return alias_ty;
            }
            return self.fail("HIR-E008", error.UndefinedSymbol, tok.span, "undefined type alias '@{s}'", .{tok.lexeme});
        }
        if (tok.kind != .ident) {
            return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected type, found '{s}'", .{tok.lexeme});
        }
        _ = self.advance();
        return self.parseTypeFromHead(tok, allow_void);
    }

    fn parseTypeFromHead(self: *Parser, head_tok: lexer_mod.Token, allow_void: bool) ParseError!ids.TypeId {
        const name = head_tok.lexeme;
        if (std.mem.eql(u8, name, "void")) {
            if (!allow_void) {
                return self.fail("HIR-E020", error.VoidNotAllowed, head_tok.span, "'void' is not allowed as a value or storage type", .{});
            }
            return types.TypePool.void_id;
        }
        if (std.mem.eql(u8, name, "bool")) return types.TypePool.bool_id;
        if (std.mem.eql(u8, name, "i8")) return types.TypePool.i8_id;
        if (std.mem.eql(u8, name, "i16")) return types.TypePool.i16_id;
        if (std.mem.eql(u8, name, "i32")) return types.TypePool.i32_id;
        if (std.mem.eql(u8, name, "i64")) return types.TypePool.i64_id;
        if (std.mem.eql(u8, name, "i128")) return types.TypePool.i128_id;
        if (std.mem.eql(u8, name, "isize")) return types.TypePool.isize_id;
        if (std.mem.eql(u8, name, "f16")) return types.TypePool.f16_id;
        if (std.mem.eql(u8, name, "bf16")) return types.TypePool.bf16_id;
        if (std.mem.eql(u8, name, "f32")) return types.TypePool.f32_id;
        if (std.mem.eql(u8, name, "f64")) return types.TypePool.f64_id;
        if (std.mem.eql(u8, name, "f128")) return types.TypePool.f128_id;

        if (std.mem.eql(u8, name, "ptr")) {
            if (self.peek().kind != .l_angle) return types.TypePool.ptr_host_id;
            const la = self.advance();
            try self.enterNesting(la.span);
            defer self.leaveNesting();

            const as_tok = try self.expect(.ident, "address space");
            const as: types.AddressSpace = if (std.mem.eql(u8, as_tok.lexeme, "host"))
                .host
            else if (std.mem.eql(u8, as_tok.lexeme, "global"))
                .global
            else if (std.mem.eql(u8, as_tok.lexeme, "shared"))
                .shared
            else if (std.mem.eql(u8, as_tok.lexeme, "constant"))
                .constant
            else if (std.mem.eql(u8, as_tok.lexeme, "private"))
                .private
            else if (std.mem.eql(u8, as_tok.lexeme, "generic"))
                .generic
            else
                return self.fail("HIR-E005", error.SyntaxError, as_tok.span, "unknown address space '{s}'", .{as_tok.lexeme});

            _ = try self.expect(.r_angle, "'>'");
            return try self.mod.types.internPtr(as);
        }

        if (std.mem.eql(u8, name, "vec") or std.mem.eql(u8, name, "svec")) {
            const is_svec = std.mem.eql(u8, name, "svec");
            const la = try self.expect(.l_angle, "'<'");
            try self.enterNesting(la.span);
            defer self.leaveNesting();

            const lanes_tok = try self.expect(.int_lit, "lane count");
            const lanes = try self.parseU32Literal(lanes_tok);
            _ = try self.expect(.comma, "','");
            const elem = try self.parseType(false);
            _ = try self.expect(.r_angle, "'>'");

            return (if (is_svec) self.mod.types.internSvec(lanes, elem) else self.mod.types.internVec(lanes, elem)) catch |err| {
                if (err == error.ResourceLimitExceeded) return err; // `parse` names it
                return self.fail("HIR-E020", err, head_tok.span, "invalid vector type: {s}", .{@errorName(err)});
            };
        }

        if (std.mem.eql(u8, name, "array")) {
            const la = try self.expect(.l_angle, "'<'");
            try self.enterNesting(la.span);
            defer self.leaveNesting();

            const len_tok = try self.expect(.int_lit, "array length");
            const len = try self.parseU64Literal(len_tok);
            _ = try self.expect(.comma, "','");
            const elem = try self.parseType(false);
            _ = try self.expect(.r_angle, "'>'");
            return try self.mod.types.internArray(len, elem);
        }

        if (std.mem.eql(u8, name, "struct") or std.mem.eql(u8, name, "packed")) {
            const is_packed = std.mem.eql(u8, name, "packed");
            const la = try self.expect(.l_angle, "'<'");
            try self.enterNesting(la.span);
            defer self.leaveNesting();

            var fields: std.ArrayList(ids.TypeId) = .empty;
            defer fields.deinit(self.ctx.allocator);

            if (self.peek().kind != .r_angle) {
                while (true) {
                    const field_ty = try self.parseType(false);
                    try fields.append(self.ctx.allocator, field_ty);
                    if (self.peek().kind == .comma) {
                        _ = self.advance();
                    } else break;
                }
            }
            _ = try self.expect(.r_angle, "'>'");
            return self.mod.types.internStruct(fields.items, is_packed) catch |err| {
                if (err == error.ResourceLimitExceeded) return err; // `parse` names it
                return self.fail("HIR-E020", err, head_tok.span, "invalid struct type: {s}", .{@errorName(err)});
            };
        }

        if (std.mem.eql(u8, name, "fnptr")) {
            const la = try self.expect(.l_angle, "'<'");
            try self.enterNesting(la.span);
            defer self.leaveNesting();

            _ = try self.expect(.l_paren, "'('");
            var params: std.ArrayList(ids.TypeId) = .empty;
            defer params.deinit(self.ctx.allocator);
            var param_exts: std.ArrayList(types.AbiExt) = .empty;
            defer param_exts.deinit(self.ctx.allocator);
            var variadic = false;
            if (self.peek().kind != .r_paren) {
                while (true) {
                    if (self.peek().kind == .ellipsis) {
                        _ = self.advance();
                        variadic = true;
                        break;
                    }
                    const p = try self.parseType(false);
                    const p_ext = try self.parseOptionalAbiExt();
                    try params.append(self.ctx.allocator, p);
                    try param_exts.append(self.ctx.allocator, p_ext);
                    if (self.peek().kind == .comma) {
                        _ = self.advance();
                    } else break;
                }
            }
            _ = try self.expect(.r_paren, "')'");
            _ = try self.expect(.arrow, "'->'");

            var results: std.ArrayList(ids.TypeId) = .empty;
            defer results.deinit(self.ctx.allocator);
            var result_exts: std.ArrayList(types.AbiExt) = .empty;
            defer result_exts.deinit(self.ctx.allocator);
            try self.parseResultTypes(&results, &result_exts);

            _ = try self.expect(.comma, "','");
            const cc_tok = try self.expect(.ident, "calling convention");
            const cc = try self.parseCallingConv(cc_tok);
            _ = try self.expect(.r_angle, "'>'");
            if (variadic and cc != .c) return self.fail("HIR-E005", error.SyntaxError, cc_tok.span, "'...' needs the calling convention c", .{});
            return try self.mod.types.internFnPtrExt(params.items, param_exts.items, results.items, result_exts.items, cc, variadic);
        }

        return self.fail("HIR-E005", error.SyntaxError, head_tok.span, "unknown type '{s}'", .{name});
    }

    fn parseCallingConv(self: *Parser, tok: lexer_mod.Token) ParseError!types.CallingConv {
        if (std.mem.eql(u8, tok.lexeme, "hir") or std.mem.eql(u8, tok.lexeme, "internal")) return .internal;
        if (std.mem.eql(u8, tok.lexeme, "c")) return .c;
        if (std.mem.eql(u8, tok.lexeme, "fast")) return .fast;
        if (std.mem.eql(u8, tok.lexeme, "tail")) return .tail;
        if (std.mem.eql(u8, tok.lexeme, "gpu_kernel")) {
            return self.fail("HIR-E004", error.UnsupportedCapability, tok.span, "GPU calling convention is not supported in M01", .{});
        }
        return self.fail("HIR-E009", error.SyntaxError, tok.span, "unknown calling convention '{s}'", .{tok.lexeme});
    }

    fn parseOptionalAbiExt(self: *Parser) ParseError!types.AbiExt {
        if (self.peek().kind != .l_bracket) return .none;
        const next_tok = self.peekNext();
        if (next_tok.kind != .ident) return .none;
        const ext: types.AbiExt = if (std.mem.eql(u8, next_tok.lexeme, "signext"))
            .signext
        else if (std.mem.eql(u8, next_tok.lexeme, "zeroext"))
            .zeroext
        else
            return .none;
        const lb = self.advance();
        try self.enterNesting(lb.span);
        defer self.leaveNesting();
        _ = self.advance();
        if (self.peek().kind != .r_bracket) {
            return self.fail("HIR-E009", error.SyntaxError, self.peek().span, "expected ']' after ABI extension attribute (only one of signext/zeroext allowed)", .{});
        }
        _ = self.advance();
        return ext;
    }

    fn parseResultTypes(self: *Parser, out: *std.ArrayList(ids.TypeId), out_exts: *std.ArrayList(types.AbiExt)) ParseError!void {
        if (self.peek().kind == .l_paren) {
            const lp = self.advance();
            try self.enterNesting(lp.span);
            defer self.leaveNesting();

            const first = try self.parseType(false);
            const first_ext = try self.parseOptionalAbiExt();
            try out.append(self.ctx.allocator, first);
            try out_exts.append(self.ctx.allocator, first_ext);
            _ = try self.expect(.comma, "',' in multi-result signature");
            while (true) {
                const ty = try self.parseType(false);
                const ty_ext = try self.parseOptionalAbiExt();
                try out.append(self.ctx.allocator, ty);
                try out_exts.append(self.ctx.allocator, ty_ext);
                if (self.peek().kind == .comma) {
                    _ = self.advance();
                } else break;
            }
            _ = try self.expect(.r_paren, "')'");
            return;
        }
        const single = try self.parseType(true);
        const single_ext = try self.parseOptionalAbiExt();
        if (!ids.TypeId.eql(single, types.TypePool.void_id)) {
            try out.append(self.ctx.allocator, single);
            try out_exts.append(self.ctx.allocator, single_ext);
        } else if (single_ext != .none) {
            return self.fail("HIR-E021", error.SyntaxError, self.peek().span, "void result cannot carry signext/zeroext attribute", .{});
        }
    }

    fn parseSymbolAttrs(self: *Parser, allow_global: bool, allow_func: bool, loc: ?*u32) ParseError!module_mod.SymbolAttrs {
        var attrs: module_mod.SymbolAttrs = .{};
        if (self.peek().kind != .l_bracket) return attrs;

        const lb = self.advance();
        try self.enterNesting(lb.span);
        defer self.leaveNesting();

        if (self.peek().kind != .r_bracket) {
            while (true) {
                const attr_tok = try self.expect(.ident, "attribute name");
                if (std.mem.eql(u8, attr_tok.lexeme, "cc") and allow_func) {
                    _ = try self.expect(.l_paren, "'('");
                    const cc_tok = try self.expect(.ident, "calling convention");
                    attrs.cc = try self.parseCallingConv(cc_tok);
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "export")) {
                    attrs.is_export = true;
                } else if (std.mem.eql(u8, attr_tok.lexeme, "readonly") and allow_global) {
                    attrs.is_readonly = true;
                } else if (std.mem.eql(u8, attr_tok.lexeme, "tls") and allow_global) {
                    attrs.is_tls = true;
                } else if (std.mem.eql(u8, attr_tok.lexeme, "align") and allow_global) {
                    _ = try self.expect(.l_paren, "'('");
                    const n_tok = try self.expect(.int_lit, "alignment");
                    const align_val = try self.parseU32Literal(n_tok);
                    if (align_val == 0 or !std.math.isPowerOfTwo(align_val)) {
                        return self.fail("HIR-E009", error.SyntaxError, n_tok.span, "alignment must be a positive power of two", .{});
                    }
                    attrs.align_bytes = align_val;
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "loc") and loc != null) {
                    try self.parseLoc(attr_tok, loc.?, null);
                } else if (std.mem.eql(u8, attr_tok.lexeme, "may_unwind")) {
                    return self.fail("HIR-E004", error.UnsupportedCapability, attr_tok.span, "attribute '{s}' requires an unimplemented extension", .{attr_tok.lexeme});
                } else {
                    return self.fail("HIR-E009", error.SyntaxError, attr_tok.span, "unknown or misplaced attribute '{s}'", .{attr_tok.lexeme});
                }

                if (self.peek().kind == .comma) {
                    _ = self.advance();
                } else break;
            }
        }
        _ = try self.expect(.r_bracket, "']'");
        return attrs;
    }

    /// The `(...)` of `loc(line, column)` in file `file`, or of `loc(file, line, column)`.
    fn parseLoc(self: *Parser, tok: lexer_mod.Token, out: *u32, file: ?u32) ParseError!void {
        if (out.* != 0) return self.fail("HIR-E009", error.SyntaxError, tok.span, "only one 'loc' is allowed", .{});
        _ = try self.expect(.l_paren, "'('");
        var n: [3]u32 = undefined;
        n[0] = try self.parseU32Literal(try self.expect(.int_lit, "file or line number"));
        _ = try self.expect(.comma, "','");
        n[1] = try self.parseU32Literal(try self.expect(.int_lit, "line or column number"));
        if (self.peek().kind == .comma) {
            _ = self.advance();
            n[2] = try self.parseU32Literal(try self.expect(.int_lit, "column number"));
        } else {
            const own = file orelse return self.fail("HIR-E009", error.SyntaxError, tok.span, "'loc' without a file number needs a function with 'loc(file, line, column)'", .{});
            n[2] = n[1];
            n[1] = n[0];
            n[0] = own;
        }
        _ = try self.expect(.r_paren, "')'");
        if (n[1] == 0 or n[1] > module_mod.Loc.max_line or n[2] > module_mod.Loc.max_col)
            return self.fail("HIR-E009", error.SyntaxError, tok.span, "'loc' needs a line from 1 to {d} and a column up to {d}", .{ module_mod.Loc.max_line, module_mod.Loc.max_col });
        if (self.unknown_file == null and !self.mod.hasFile(n[0])) self.unknown_file = .{ .number = n[0], .span = tok.span };
        out.* = try self.mod.internLoc(.{ .file = n[0], .line = n[1], .col = n[2] });
    }

    /// `file N "name"`, with `\\` and `\"` in the name for a backslash and a quote.
    fn parseFile(self: *Parser) ParseError!void {
        const num_tok = try self.expect(.int_lit, "file number");
        const number = try self.parseU32Literal(num_tok);
        const str = try self.expect(.string_lit, "file name");
        if (number == 0) return self.fail("HIR-E009", error.SyntaxError, num_tok.span, "file numbers start at 1", .{});
        if (self.mod.hasFile(number)) return self.fail("HIR-E007", error.DuplicateSymbol, num_tok.span, "duplicate file {d}", .{number});
        const name = try self.ctx.allocator.alloc(u8, str.lexeme.len);
        defer self.ctx.allocator.free(name);
        var len: usize = 0;
        var i: usize = 0;
        while (i < str.lexeme.len) : (i += 1) {
            if (str.lexeme[i] == '\\') {
                i += 1;
                if (str.lexeme[i] != '\\' and str.lexeme[i] != '"') return self.fail("HIR-E005", error.SyntaxError, str.span, "unknown escape in a file name", .{});
            }
            name[len] = str.lexeme[i];
            len += 1;
        }
        if (!module_mod.Module.validFileName(name[0..len])) return self.fail("HIR-E009", error.SyntaxError, str.span, "a file name has 1 to 4096 bytes and no control characters", .{});
        try self.mod.addFile(number, name[0..len]);
    }

    fn parseMemAttrs(self: *Parser, allow_volatile: bool) ParseError!module_mod.MemAttrs {
        var attrs: module_mod.MemAttrs = .{};
        if (self.peek().kind != .l_bracket) return attrs;

        const lb = self.advance();
        try self.enterNesting(lb.span);
        defer self.leaveNesting();

        if (self.peek().kind != .r_bracket) {
            while (true) {
                const attr_tok = try self.expect(.ident, "memory attribute");
                if (std.mem.eql(u8, attr_tok.lexeme, "align")) {
                    _ = try self.expect(.l_paren, "'('");
                    const n_tok = try self.expect(.int_lit, "alignment");
                    const align_val = try self.parseU32Literal(n_tok);
                    if (align_val == 0 or !std.math.isPowerOfTwo(align_val)) {
                        return self.fail("HIR-E009", error.SyntaxError, n_tok.span, "alignment must be a positive power of two", .{});
                    }
                    attrs.align_bytes = align_val;
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "volatile") and allow_volatile) {
                    attrs.is_volatile = true;
                } else if (std.mem.eql(u8, attr_tok.lexeme, "loc")) {
                    try self.parseLoc(attr_tok, &self.inst_loc, self.func_file);
                } else {
                    return self.fail("HIR-E009", error.SyntaxError, attr_tok.span, "unknown memory attribute '{s}'", .{attr_tok.lexeme});
                }
                if (self.peek().kind == .comma) {
                    _ = self.advance();
                } else break;
            }
        }
        _ = try self.expect(.r_bracket, "']'");
        return attrs;
    }

    fn parseAtomicOrderName(self: *Parser, tok: lexer_mod.Token) ParseError!module_mod.AtomicOrder {
        if (std.mem.eql(u8, tok.lexeme, "relaxed")) return .relaxed;
        if (std.mem.eql(u8, tok.lexeme, "acquire")) return .acquire;
        if (std.mem.eql(u8, tok.lexeme, "release")) return .release;
        if (std.mem.eql(u8, tok.lexeme, "acq_rel")) return .acq_rel;
        if (std.mem.eql(u8, tok.lexeme, "seq_cst")) return .seq_cst;
        return self.fail("HIR-E009", error.SyntaxError, tok.span, "unknown atomic memory ordering '{s}'", .{tok.lexeme});
    }

    fn parseAtomicScopeName(self: *Parser, tok: lexer_mod.Token) ParseError!module_mod.AtomicScope {
        if (std.mem.eql(u8, tok.lexeme, "system")) return .system;
        if (std.mem.eql(u8, tok.lexeme, "workgroup")) return .workgroup;
        if (std.mem.eql(u8, tok.lexeme, "device")) return .device;
        if (std.mem.eql(u8, tok.lexeme, "subgroup")) return .subgroup;
        return self.fail("HIR-E009", error.SyntaxError, tok.span, "unknown atomic scope '{s}'", .{tok.lexeme});
    }

    fn parseAtomicAttrs(self: *Parser, is_cmpxchg: bool, allow_align: bool) ParseError!module_mod.AtomicAttrs {
        var attrs: module_mod.AtomicAttrs = .{};
        var saw_order = false;
        var saw_success = false;
        var saw_failure = false;

        const lb = try self.expect(.l_bracket, "'['");
        try self.enterNesting(lb.span);
        defer self.leaveNesting();

        if (self.peek().kind != .r_bracket) {
            while (true) {
                const attr_tok = try self.expect(.ident, "atomic attribute");
                if (std.mem.eql(u8, attr_tok.lexeme, "order") and !is_cmpxchg) {
                    _ = try self.expect(.l_paren, "'('");
                    const ord_tok = try self.expect(.ident, "memory ordering");
                    attrs.order = try self.parseAtomicOrderName(ord_tok);
                    saw_order = true;
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "success") and is_cmpxchg) {
                    _ = try self.expect(.l_paren, "'('");
                    const ord_tok = try self.expect(.ident, "success ordering");
                    attrs.order = try self.parseAtomicOrderName(ord_tok);
                    saw_success = true;
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "failure") and is_cmpxchg) {
                    _ = try self.expect(.l_paren, "'('");
                    const ord_tok = try self.expect(.ident, "failure ordering");
                    attrs.failure_order = try self.parseAtomicOrderName(ord_tok);
                    saw_failure = true;
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "scope")) {
                    _ = try self.expect(.l_paren, "'('");
                    const sc_tok = try self.expect(.ident, "atomic scope");
                    attrs.scope = try self.parseAtomicScopeName(sc_tok);
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "align") and allow_align) {
                    _ = try self.expect(.l_paren, "'('");
                    const n_tok = try self.expect(.int_lit, "alignment");
                    const align_val = try self.parseU32Literal(n_tok);
                    if (align_val == 0 or !std.math.isPowerOfTwo(align_val)) {
                        return self.fail("HIR-E009", error.SyntaxError, n_tok.span, "alignment must be a positive power of two", .{});
                    }
                    attrs.align_bytes = align_val;
                    _ = try self.expect(.r_paren, "')'");
                } else if (std.mem.eql(u8, attr_tok.lexeme, "loc")) {
                    try self.parseLoc(attr_tok, &self.inst_loc, self.func_file);
                } else {
                    return self.fail("HIR-E009", error.SyntaxError, attr_tok.span, "unknown or invalid atomic attribute '{s}'", .{attr_tok.lexeme});
                }
                if (self.peek().kind == .comma) {
                    _ = self.advance();
                } else break;
            }
        }
        _ = try self.expect(.r_bracket, "']'");

        if (is_cmpxchg) {
            if (!saw_success or !saw_failure) {
                return self.fail("HIR-E009", error.SyntaxError, lb.span, "atomic.cmpxchg requires both success(...) and failure(...) attributes", .{});
            }
        } else {
            if (!saw_order) {
                return self.fail("HIR-E009", error.SyntaxError, lb.span, "atomic instruction requires order(...) attribute", .{});
            }
        }
        return attrs;
    }

    fn parseLiteral(self: *Parser) ParseError!module_mod.Literal {
        const tok = self.peek();
        switch (tok.kind) {
            .int_lit => {
                _ = self.advance();
                const v = try self.parseIntLiteral(tok);
                return .{ .int = v };
            },
            .float_lit => {
                _ = self.advance();
                const f = std.fmt.parseFloat(f64, tok.lexeme) catch {
                    return self.fail("HIR-E005", error.SyntaxError, tok.span, "invalid float literal '{s}'", .{tok.lexeme});
                };
                return .{ .float_f64 = f };
            },
            .minus => {
                _ = self.advance();
                const next_tok = try self.expect(.ident, "'inf'");
                if (std.mem.eql(u8, next_tok.lexeme, "inf")) {
                    return .{ .float_f64 = -std.math.inf(f64) };
                }
                return self.fail("HIR-E005", error.SyntaxError, next_tok.span, "unexpected '-{s}'", .{next_tok.lexeme});
            },
            .ident => {
                _ = self.advance();
                if (std.mem.eql(u8, tok.lexeme, "true")) return .{ .boolean = true };
                if (std.mem.eql(u8, tok.lexeme, "false")) return .{ .boolean = false };
                if (std.mem.eql(u8, tok.lexeme, "null")) return .null_ptr;
                if (std.mem.eql(u8, tok.lexeme, "inf")) return .{ .float_f64 = std.math.inf(f64) };
                if (std.mem.eql(u8, tok.lexeme, "nan")) return .{ .float_f64 = std.math.nan(f64) };
                if (std.mem.eql(u8, tok.lexeme, "bits")) {
                    const la = try self.expect(.l_angle, "'<'");
                    try self.enterNesting(la.span);
                    const bits_ty = try self.parseType(false);
                    _ = try self.expect(.r_angle, "'>'");
                    self.leaveNesting();

                    const lp = try self.expect(.l_paren, "'('");
                    try self.enterNesting(lp.span);
                    const bits_tok = try self.expect(.int_lit, "hex bit pattern");
                    const bits_val = try self.parseU64Literal(bits_tok);
                    _ = try self.expect(.r_paren, "')'");
                    self.leaveNesting();
                    return .{ .float_bits = .{ .ty = bits_ty, .bits = bits_val } };
                }
                return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected literal, found '{s}'", .{tok.lexeme});
            },
            else => return self.fail("HIR-E005", error.SyntaxError, tok.span, "expected literal, found '{s}'", .{tok.lexeme}),
        }
    }

    fn parseGlobalInit(self: *Parser) ParseError!module_mod.GlobalInit {
        const tok = self.peek();
        if (tok.kind == .ident and std.mem.eql(u8, tok.lexeme, "zero")) {
            _ = self.advance();
            return .zero;
        }
        if (tok.kind == .ident and std.mem.eql(u8, tok.lexeme, "addr")) {
            _ = self.advance();
            if (self.peek().kind == .l_paren) {
                const lp = self.advance();
                try self.enterNesting(lp.span);
                const sym_tok = try self.expect(.global_id, "@symbol");
                var offset: i32 = 0;
                if (self.peek().kind == .comma) {
                    _ = self.advance();
                    const tok_off = try self.expect(.int_lit, "byte offset");
                    offset = std.math.cast(i32, try self.parseIntLiteral(tok_off)) orelse
                        return self.fail("HIR-E005", error.SyntaxError, tok_off.span, "the offset of addr(@{s}, ...) must fit in 32 signed bits, found '{s}'", .{ sym_tok.lexeme, tok_off.lexeme });
                }
                _ = try self.expect(.r_paren, "')'");
                self.leaveNesting();
                return .{ .addr_sym = .{ .sym = try self.mod.internSymbol(sym_tok.lexeme), .offset = offset } };
            }
            const sym_tok = try self.expect(.global_id, "@symbol");
            return .{ .addr_sym = .{ .sym = try self.mod.internSymbol(sym_tok.lexeme) } };
        }
        if (tok.kind == .l_bracket or tok.kind == .l_brace) {
            const is_struct = tok.kind == .l_brace;
            const close_kind: lexer_mod.TokenKind = if (is_struct) .r_brace else .r_bracket;
            _ = self.advance();
            try self.enterNesting(tok.span);
            defer self.leaveNesting();

            var elems: std.ArrayList(module_mod.GlobalInit) = .empty;
            defer elems.deinit(self.ctx.allocator);

            if (self.peek().kind != close_kind) {
                while (true) {
                    const elem = try self.parseGlobalInit();
                    try elems.append(self.ctx.allocator, elem);
                    if (self.peek().kind == .comma) {
                        _ = self.advance();
                    } else break;
                }
            }
            _ = try self.expect(close_kind, if (is_struct) "'}'" else "']'");
            const span = try self.mod.appendGlobalInits(elems.items);
            return .{ .aggregate = .{ .elements = span, .is_struct = is_struct } };
        }
        return .{ .scalar = try self.parseLiteral() };
    }

    fn checkModuleSymbolFree(self: *Parser, name: []const u8, span: diag.SourceSpan) ParseError!void {
        if (self.mod.symbols.lookup(name)) |sym| {
            for (self.mod.globals.items) |g| {
                if (ids.SymbolId.eql(g.name, sym)) {
                    return self.fail("HIR-E007", error.DuplicateSymbol, span, "duplicate module symbol '@{s}'", .{name});
                }
            }
            for (self.mod.functions.items) |f| {
                if (ids.SymbolId.eql(f.name, sym)) {
                    return self.fail("HIR-E007", error.DuplicateSymbol, span, "duplicate module symbol '@{s}'", .{name});
                }
            }
        }
    }

    fn parseDecl(self: *Parser) ParseError!void {
        const kw = self.peek();
        if (kw.kind != .ident) {
            return self.fail("HIR-E005", error.SyntaxError, kw.span, "expected top-level declaration, found '{s}'", .{kw.lexeme});
        }

        if (std.mem.eql(u8, kw.lexeme, "type")) {
            _ = self.advance();
            const name_tok = try self.expect(.global_id, "@type_name");
            if (self.mod.findTypeAlias(name_tok.lexeme) != null) {
                return self.fail("HIR-E007", error.DuplicateSymbol, name_tok.span, "duplicate type alias '@{s}'", .{name_tok.lexeme});
            }
            _ = try self.expect(.equal, "'='");
            const ty = try self.parseType(false);
            try self.mod.addTypeAlias(name_tok.lexeme, ty, kw.span);
            return;
        }

        if (std.mem.eql(u8, kw.lexeme, "file")) {
            _ = self.advance();
            return self.parseFile();
        }

        if (std.mem.eql(u8, kw.lexeme, "global")) {
            _ = self.advance();
            const name_tok = try self.expect(.global_id, "@global_name");
            try self.checkModuleSymbolFree(name_tok.lexeme, name_tok.span);
            _ = try self.expect(.colon, "':'");
            const ty = try self.parseType(false);
            const attrs = try self.parseSymbolAttrs(true, false, null);
            _ = try self.expect(.equal, "'='");
            const init_val = try self.parseGlobalInit();
            const sym = try self.mod.internSymbol(name_tok.lexeme);
            _ = try self.mod.addGlobal(.{
                .name = sym,
                .ty = ty,
                .attrs = attrs,
                .is_extern = false,
                .init = init_val,
                .span = kw.span,
            });
            return;
        }

        if (std.mem.eql(u8, kw.lexeme, "extern")) {
            _ = self.advance();
            const sub_tok = try self.expect(.ident, "'func' or 'global'");
            if (std.mem.eql(u8, sub_tok.lexeme, "global")) {
                const name_tok = try self.expect(.global_id, "@global_name");
                try self.checkModuleSymbolFree(name_tok.lexeme, name_tok.span);
                _ = try self.expect(.colon, "':'");
                const ty = try self.parseType(false);
                const attrs = try self.parseSymbolAttrs(true, false, null);
                const sym = try self.mod.internSymbol(name_tok.lexeme);
                _ = try self.mod.addGlobal(.{
                    .name = sym,
                    .ty = ty,
                    .attrs = attrs,
                    .is_extern = true,
                    .init = null,
                    .span = kw.span,
                });
                return;
            }
            if (std.mem.eql(u8, sub_tok.lexeme, "func")) {
                try self.parseFuncDecl(true, kw.span);
                return;
            }
            return self.fail("HIR-E005", error.SyntaxError, sub_tok.span, "expected 'func' or 'global' after 'extern'", .{});
        }

        if (std.mem.eql(u8, kw.lexeme, "func")) {
            _ = self.advance();
            try self.parseFuncDecl(false, kw.span);
            return;
        }

        if (std.mem.eql(u8, kw.lexeme, "kernel")) {
            return self.fail("HIR-E004", error.UnsupportedCapability, kw.span, "GPU kernels are an unimplemented extension", .{});
        }

        return self.fail("HIR-E005", error.SyntaxError, kw.span, "unknown declaration keyword '{s}'", .{kw.lexeme});
    }

    fn parseFuncDecl(self: *Parser, is_extern: bool, decl_span: diag.SourceSpan) ParseError!void {
        const name_tok = try self.expect(.global_id, "@func_name");
        try self.checkModuleSymbolFree(name_tok.lexeme, name_tok.span);
        self.cur_func_name = name_tok.lexeme;
        defer self.cur_func_name = null;

        const lp = try self.expect(.l_paren, "'('");
        try self.enterNesting(lp.span);

        var param_names: std.ArrayList([]const u8) = .empty;
        defer param_names.deinit(self.ctx.allocator);
        var param_types: std.ArrayList(ids.TypeId) = .empty;
        defer param_types.deinit(self.ctx.allocator);
        var param_exts: std.ArrayList(types.AbiExt) = .empty;
        defer param_exts.deinit(self.ctx.allocator);

        var variadic = false;
        if (self.peek().kind != .r_paren) {
            while (true) {
                if (self.peek().kind == .ellipsis) {
                    if (!is_extern) return self.fail("HIR-E004", error.UnsupportedCapability, self.peek().span, "a variadic function can only be declared: reading its arguments is an unimplemented extension", .{});
                    _ = self.advance();
                    variadic = true;
                    break;
                }
                const p_name = try self.expect(.local_id, "%param_name");
                for (param_names.items) |prev| {
                    if (std.mem.eql(u8, prev, p_name.lexeme)) {
                        return self.fail("HIR-E007", error.DuplicateSymbol, p_name.span, "duplicate function parameter '%{s}'", .{p_name.lexeme});
                    }
                }
                _ = try self.expect(.colon, "':'");
                const p_ty = try self.parseType(false);
                const p_ext = try self.parseOptionalAbiExt();
                try param_names.append(self.ctx.allocator, p_name.lexeme);
                try param_types.append(self.ctx.allocator, p_ty);
                try param_exts.append(self.ctx.allocator, p_ext);
                if (self.peek().kind == .comma) {
                    _ = self.advance();
                } else break;
            }
        }
        _ = try self.expect(.r_paren, "')'");
        self.leaveNesting();

        _ = try self.expect(.arrow, "'->'");
        var result_types: std.ArrayList(ids.TypeId) = .empty;
        defer result_types.deinit(self.ctx.allocator);
        var result_exts: std.ArrayList(types.AbiExt) = .empty;
        defer result_exts.deinit(self.ctx.allocator);
        try self.parseResultTypes(&result_types, &result_exts);

        var loc: u32 = 0;
        const attrs = try self.parseSymbolAttrs(false, true, if (is_extern) null else &loc);
        const cc: types.CallingConv = attrs.cc orelse .internal;

        const func_id = try self.mod.createFunction(
            name_tok.lexeme,
            param_types.items,
            result_types.items,
            cc,
            is_extern,
        );
        const func = self.mod.getFunction(func_id).?;
        func.variadic = variadic;
        func.attrs = attrs;
        func.span = decl_span;
        func.loc = loc;
        self.func_file = if (self.mod.getLoc(loc)) |l| l.file else null;

        for (param_names.items, 0..) |p_name, idx| {
            const sym = try self.mod.internSymbol(p_name);
            func.setFuncParamName(idx, sym);
            func.setParamExt(idx, param_exts.items[idx]);
        }
        for (result_exts.items, 0..) |r_ext, idx| {
            func.setResultExt(idx, r_ext);
        }

        if (is_extern) return;

        // An error leaves the buffers in `func`, which the module frees.
        try self.scratch.lend(func, self.ctx.allocator);
        try self.parseFuncBody(func, param_names.items);
        try self.scratch.reclaim(func, self.ctx.allocator);
    }

    /// Whether the current token starts a block label. Valid at instruction boundaries of a
    /// function body, whose labels `scanBlockHeaders` has collected.
    fn atBlockHeader(self: *Parser) bool {
        const hs = self.headers.items;
        while (self.next_header < hs.len and hs[self.next_header].span.start < self.cur.span.start) self.next_header += 1;
        return self.next_header < hs.len and hs[self.next_header].span.start == self.cur.span.start;
    }

    /// Collects the block labels of the function body that starts at `cur` (just after its `{`):
    /// identifiers at brace depth 1 followed by `:`, or by a balanced `(...)` and `:`, which
    /// distinguishes `block(params):` from an edge or a call. `T:value` in an argument list is none.
    fn scanBlockHeaders(self: *Parser) ParseError!void {
        self.headers.clearRetainingCapacity();
        self.open_parens.clearRetainingCapacity();
        self.next_header = 0;
        var lex: lexer_mod.Lexer = .{
            .source = self.lex.source,
            .pos = self.cur.span.start,
            .line = self.cur.span.line,
            .col = self.cur.span.col,
        };
        var brace_depth: u32 = 1;
        var waiting: usize = 0; // candidates whose `)` has not been seen
        var tok = lex.next();
        var in_list = false; // after `(` or `,`: the type of a variadic argument, not a label
        // Past the closing brace only an unbalanced `name(` keeps the scan going.
        while (tok.kind != .eof and (brace_depth > 0 or waiting > 0)) {
            const next = lex.next();
            switch (tok.kind) {
                .l_brace => brace_depth += @intFromBool(brace_depth > 0),
                .r_brace => brace_depth -= @intFromBool(brace_depth > 0),
                .ident => if (brace_depth == 1 and !in_list and (next.kind == .colon or next.kind == .l_paren)) {
                    try self.headers.append(self.ctx.allocator, .{ .name = tok.lexeme, .span = tok.span, .confirmed = next.kind == .colon });
                    if (next.kind == .l_paren) {
                        try self.open_parens.append(self.ctx.allocator, @intCast(self.headers.items.len - 1));
                        waiting += 1;
                        in_list = true;
                        tok = lex.next(); // the `(` belongs to the candidate just pushed
                        continue;
                    }
                },
                .l_paren => if (waiting > 0) try self.open_parens.append(self.ctx.allocator, null),
                .r_paren => if (self.open_parens.pop()) |owner| if (owner) |h| {
                    self.headers.items[h].confirmed = next.kind == .colon;
                    waiting -= 1;
                },
                else => {},
            }
            in_list = tok.kind == .l_paren or tok.kind == .comma;
            tok = next;
        }
        var kept: usize = 0;
        for (self.headers.items) |h| {
            if (!h.confirmed) continue;
            self.headers.items[kept] = h;
            kept += 1;
        }
        self.headers.shrinkRetainingCapacity(kept);
    }

    fn parseFuncBody(self: *Parser, func: *module_mod.Function, param_names: []const []const u8) ParseError!void {
        const lbrace = try self.expect(.l_brace, "'{'");
        try self.enterNesting(lbrace.span);
        defer self.leaveNesting();

        var block_map: std.StringHashMapUnmanaged(ids.BlockId) = .empty;
        defer block_map.deinit(self.ctx.allocator);

        var value_map: std.StringHashMapUnmanaged(ids.ValueId) = .empty;
        defer value_map.deinit(self.ctx.allocator);

        for (param_names, 0..) |p_name, idx| {
            try value_map.put(self.ctx.allocator, p_name, func.params.items[idx]);
        }

        // Pre-register all block labels at brace depth 1 so forward jump/branch targets resolve directly.
        try self.scanBlockHeaders();
        for (self.headers.items) |h| {
            if (block_map.contains(h.name)) {
                return self.fail("HIR-E007", error.DuplicateSymbol, h.span, "duplicate block label '{s}'", .{h.name});
            }
            const blk_sym = try self.mod.internSymbol(h.name);
            const blk_id = try func.createNamedBlock(self.ctx.allocator, blk_sym, self.ctx.limits);
            try block_map.put(self.ctx.allocator, h.name, blk_id);
        }

        if (func.blocks.items.len == 0) {
            return self.fail("HIR-E005", error.SyntaxError, self.peek().span, "function body must contain at least one block", .{});
        }

        var pending_refs: std.ArrayList(PendingValueRef) = .empty;
        defer pending_refs.deinit(self.ctx.allocator);

        while (self.peek().kind != .r_brace) {
            if (self.peek().kind == .eof) {
                return self.fail("HIR-E005", error.SyntaxError, self.peek().span, "unexpected EOF inside function body", .{});
            }
            if (!self.atBlockHeader()) {
                return self.fail("HIR-E005", error.SyntaxError, self.peek().span, "expected block label, found '{s}'", .{self.peek().lexeme});
            }

            const blk_tok = self.advance();
            const blk_id = block_map.get(blk_tok.lexeme).?;
            self.cur_block_name = blk_tok.lexeme;
            defer self.cur_block_name = null;

            if (self.peek().kind == .l_paren) {
                const lp = self.advance();
                try self.enterNesting(lp.span);
                if (self.peek().kind != .r_paren) {
                    while (true) {
                        const bp_tok = try self.expect(.local_id, "%block_param");
                        if (value_map.contains(bp_tok.lexeme)) {
                            return self.fail("HIR-E007", error.DuplicateSymbol, bp_tok.span, "duplicate SSA value '%{s}'", .{bp_tok.lexeme});
                        }
                        _ = try self.expect(.colon, "':'");
                        const bp_ty = try self.parseType(false);
                        const bp_sym = try self.mod.internSymbol(bp_tok.lexeme);
                        const val_id = func.addNamedBlockParam(self.ctx.allocator, blk_id, bp_sym, bp_ty, &self.mod.types, self.ctx.limits) catch |err| {
                            if (err == error.EntryBlockParamNotAllowed) {
                                return self.fail("HIR-E005", err, bp_tok.span, "entry block '{s}' cannot have parameters", .{blk_tok.lexeme});
                            }
                            return err;
                        };
                        try value_map.put(self.ctx.allocator, bp_tok.lexeme, val_id);
                        if (self.peek().kind == .comma) {
                            _ = self.advance();
                        } else break;
                    }
                }
                _ = try self.expect(.r_paren, "')'");
                self.leaveNesting();
            }
            _ = try self.expect(.colon, "':'");

            // Label scanning created the block, so its instruction list is still empty.
            try self.scratch.lendBlock(&func.blocks.items[blk_id.toIndex().?], self.ctx.allocator);
            var saw_terminator = false;
            while (self.peek().kind != .r_brace and !self.atBlockHeader()) {
                if (saw_terminator) {
                    return self.fail("HIR-E005", error.SyntaxError, self.peek().span, "unexpected instruction after block terminator", .{});
                }
                saw_terminator = try self.parseInstruction(func, blk_id, &block_map, &value_map, &pending_refs);
            }
            if (!saw_terminator) {
                return self.fail("HIR-E005", error.SyntaxError, self.peek().span, "block '{s}' missing terminator", .{blk_tok.lexeme});
            }
            try self.scratch.reclaimBlock(&func.blocks.items[blk_id.toIndex().?], self.ctx.allocator);
        }
        _ = try self.expect(.r_brace, "'}'");

        // Patch forward SSA value references.
        for (pending_refs.items) |ref| {
            const val_id = value_map.get(ref.name) orelse {
                return self.fail("HIR-E008", error.UndefinedSymbol, ref.span, "undefined SSA value '%{s}'", .{ref.name});
            };
            switch (ref.kind) {
                .rich_operand => func.rich_operand_pool.items[ref.pool_index] = .{ .value = val_id },
                .edge_arg => func.edge_arg_pool.items[ref.pool_index] = .{ .value = val_id },
            }
        }
    }

    /// `T:` before an argument that a variadic callee has no parameter for.
    fn parseVarargType(self: *Parser, tys: *std.ArrayList(ids.TypeId)) ParseError!void {
        const tok = self.peek();
        const typed = switch (tok.kind) {
            .global_id => true,
            .ident => for ([_][]const u8{ "true", "false", "null", "inf", "nan", "bits" }) |w| {
                if (std.mem.eql(u8, tok.lexeme, w)) break false;
            } else true,
            else => false,
        };
        if (!typed) {
            if (tys.items.len > 0) return self.fail("HIR-E005", error.SyntaxError, tok.span, "an argument after a typed one needs its type too", .{});
            return;
        }
        try tys.append(self.ctx.allocator, try self.parseType(false));
        _ = try self.expect(.colon, "':'");
    }

    fn parseOperand(
        self: *Parser,
        value_map: *const std.StringHashMapUnmanaged(ids.ValueId),
        pending_out: *std.ArrayList(PendingValueRef),
        pending_kind: PendingRefKind,
        base_pool_idx: usize,
        offset_in_slice: usize,
    ) ParseError!module_mod.Operand {
        const tok = self.peek();
        if (tok.kind == .local_id) {
            _ = self.advance();
            if (value_map.get(tok.lexeme)) |val_id| {
                return .{ .value = val_id };
            }
            try pending_out.append(self.ctx.allocator, .{
                .kind = pending_kind,
                .pool_index = @intCast(base_pool_idx + offset_in_slice),
                .name = tok.lexeme,
                .span = tok.span,
            });
            return .{ .value = .invalid };
        }
        return .{ .literal = try self.parseLiteral() };
    }

    fn parseEdge(
        self: *Parser,
        func: *module_mod.Function,
        block_map: *const std.StringHashMapUnmanaged(ids.BlockId),
        value_map: *const std.StringHashMapUnmanaged(ids.ValueId),
        pending_refs: *std.ArrayList(PendingValueRef),
    ) ParseError!module_mod.Edge {
        const blk_tok = try self.expect(.ident, "target block label");
        const target = block_map.get(blk_tok.lexeme) orelse {
            return self.fail("HIR-E008", error.UndefinedSymbol, blk_tok.span, "undefined block label '{s}'", .{blk_tok.lexeme});
        };

        var args: std.ArrayList(module_mod.Operand) = .empty;
        defer args.deinit(self.ctx.allocator);

        if (self.peek().kind == .l_paren) {
            const lp = self.advance();
            try self.enterNesting(lp.span);
            if (self.peek().kind != .r_paren) {
                const base_idx = func.edge_arg_pool.items.len;
                while (true) {
                    const op = try self.parseOperand(value_map, pending_refs, .edge_arg, base_idx, args.items.len);
                    try args.append(self.ctx.allocator, op);
                    if (self.peek().kind == .comma) {
                        _ = self.advance();
                    } else break;
                }
            }
            _ = try self.expect(.r_paren, "')'");
            self.leaveNesting();
        }

        const span = try func.appendEdgeArgs(self.ctx.allocator, args.items);
        return .{ .target = target, .args = span };
    }

    fn parseInstruction(
        self: *Parser,
        func: *module_mod.Function,
        blk_id: ids.BlockId,
        block_map: *const std.StringHashMapUnmanaged(ids.BlockId),
        value_map: *std.StringHashMapUnmanaged(ids.ValueId),
        pending_refs: *std.ArrayList(PendingValueRef),
    ) ParseError!bool {
        var start_span = self.peek().span;
        self.inst_loc = 0;

        var result_names_raw: std.ArrayList(lexer_mod.Token) = .empty;
        defer result_names_raw.deinit(self.ctx.allocator);

        if (self.peek().kind == .local_id) {
            while (true) {
                const res_tok = try self.expect(.local_id, "%result");
                if (value_map.contains(res_tok.lexeme)) {
                    return self.fail("HIR-E007", error.DuplicateSymbol, res_tok.span, "duplicate SSA value '%{s}'", .{res_tok.lexeme});
                }
                for (result_names_raw.items) |prev| {
                    if (std.mem.eql(u8, prev.lexeme, res_tok.lexeme)) {
                        return self.fail("HIR-E007", error.DuplicateSymbol, res_tok.span, "duplicate SSA result '%{s}'", .{res_tok.lexeme});
                    }
                }
                try result_names_raw.append(self.ctx.allocator, res_tok);
                if (self.peek().kind == .comma) {
                    _ = self.advance();
                } else break;
            }
            _ = try self.expect(.equal, "'='");
        }

        const op_tok = try self.expect(.ident, "instruction opcode");
        if (std.mem.eql(u8, op_tok.lexeme, "invoke") or std.mem.eql(u8, op_tok.lexeme, "lifetime.end")) {
            return self.fail("HIR-E004", error.UnsupportedCapability, op_tok.span, "opcode '{s}' requires an unimplemented extension", .{op_tok.lexeme});
        }

        // A `tailcall` is kept as a marked call and the `ret` of its results.
        const tail = std.mem.eql(u8, op_tok.lexeme, "tailcall") or std.mem.eql(u8, op_tok.lexeme, "tailcall.indirect");
        const mnemonic = if (tail) op_tok.lexeme["tail".len..] else op_tok.lexeme;
        if (tail and result_names_raw.items.len != 0) {
            return self.fail("HIR-E005", error.SyntaxError, op_tok.span, "terminator '{s}' cannot produce SSA results", .{op_tok.lexeme});
        }

        // Handle `const.@Alias` where `.` stopped before `@`.
        var split_op: opcodes.SplitMnemonic = undefined;
        var explicit_ty: ids.TypeId = types.TypePool.void_id;
        if (self.peek().kind == .dot and self.peekNext().kind == .global_id) {
            const base_op = opcodes.lookup(op_tok.lexeme) orelse {
                return self.fail("HIR-E006", error.UnknownOpcode, op_tok.span, "unknown opcode '{s}'", .{op_tok.lexeme});
            };
            const meta = opcodes.info(base_op);
            if (!meta.has_type_param) {
                return self.fail("HIR-E006", error.UnknownOpcode, op_tok.span, "opcode '{s}' does not accept a type parameter", .{op_tok.lexeme});
            }
            _ = self.advance(); // consume '.'
            explicit_ty = try self.parseType(false);
            split_op = .{ .op = base_op, .type_suffix = null };
        } else {
            split_op = opcodes.resolveMnemonic(mnemonic) orelse {
                return self.fail("HIR-E006", error.UnknownOpcode, op_tok.span, "unknown or malformed opcode '{s}'", .{op_tok.lexeme});
            };
            if (split_op.type_suffix) |suffix| {
                const head_tok: lexer_mod.Token = .{ .kind = .ident, .lexeme = suffix, .span = op_tok.span };
                explicit_ty = try self.parseTypeFromHead(head_tok, false);
            }
        }

        var n_roots: ?usize = null;
        var varargs: std.ArrayList(ids.TypeId) = .empty;
        defer varargs.deinit(self.ctx.allocator);
        const meta = opcodes.info(split_op.op);
        if (meta.is_terminator and result_names_raw.items.len != 0) {
            return self.fail("HIR-E005", error.SyntaxError, op_tok.span, "terminator '{s}' cannot produce SSA results", .{meta.mnemonic});
        }

        switch (meta.result_count) {
            .zero => if (result_names_raw.items.len != 0) {
                return self.fail("HIR-E005", error.SyntaxError, op_tok.span, "opcode '{s}' produces zero results", .{meta.mnemonic});
            },
            .one => if (result_names_raw.items.len != 1) {
                return self.fail("HIR-E005", error.SyntaxError, op_tok.span, "opcode '{s}' requires exactly 1 SSA result", .{meta.mnemonic});
            },
            .two => if (result_names_raw.items.len != 2) {
                return self.fail("HIR-E005", error.SyntaxError, op_tok.span, "opcode '{s}' requires exactly 2 SSA results", .{meta.mnemonic});
            },
            .variadic => {},
        }

        var operands: std.ArrayList(module_mod.Operand) = .empty;
        defer operands.deinit(self.ctx.allocator);
        var extra: module_mod.InstExtra = .none;
        const base_op_idx = func.rich_operand_pool.items.len;

        switch (meta.syntax) {
            .const_lit => {
                const lit = try self.parseLiteral();
                try operands.append(self.ctx.allocator, .{ .literal = lit });
            },
            .unop => {
                const a = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, a);
            },
            .binop => {
                const a = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, a);
                _ = try self.expect(.comma, "','");
                const b = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, b);
            },
            .ternop => {
                const a = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, a);
                _ = try self.expect(.comma, "','");
                const b = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, b);
                _ = try self.expect(.comma, "','");
                const c = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 2);
                try operands.append(self.ctx.allocator, c);
            },
            .guard => {
                const cond = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, cond);
                _ = try self.expect(.comma, "','");
                const code_tok = try self.expect(.ident, "trap code");
                extra = .{ .trap_code = try self.mod.internSymbol(code_tok.lexeme) };
            },
            .addr => {
                const sym_tok = try self.expect(.global_id, "@symbol");
                extra = .{ .symbol = try self.mod.internSymbol(sym_tok.lexeme) };
            },
            .stackalloc => {
                const count_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, count_op);
                extra = .{ .mem_attrs = try self.parseMemAttrs(false) };
            },
            .fieldaddr => {
                const base_ptr = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, base_ptr);
                _ = try self.expect(.comma, "','");
                const idx_tok = try self.expect(.int_lit, "field index");
                extra = .{ .field_index = try self.parseU32Literal(idx_tok) };
            },
            .load => {
                const ptr_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, ptr_op);
                extra = .{ .mem_attrs = try self.parseMemAttrs(true) };
            },
            .store => {
                const ptr_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, ptr_op);
                _ = try self.expect(.comma, "','");
                const val_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, val_op);
                extra = .{ .mem_attrs = try self.parseMemAttrs(true) };
            },
            .shuffle => {
                const v0 = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, v0);
                _ = try self.expect(.comma, "','");
                const v1 = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, v1);
                _ = try self.expect(.comma, "','");
                const lb = try self.expect(.l_bracket, "'['");
                try self.enterNesting(lb.span);
                const start_u32: u32 = @intCast(func.shuffle_indices.items.len);
                if (self.peek().kind != .r_bracket) {
                    while (true) {
                        const idx_tok = try self.expect(.int_lit, "shuffle lane index");
                        const lane_idx = try self.parseU32Literal(idx_tok);
                        try func.shuffle_indices.append(self.ctx.allocator, lane_idx);
                        if (self.peek().kind == .comma) {
                            _ = self.advance();
                        } else break;
                    }
                }
                _ = try self.expect(.r_bracket, "']'");
                self.leaveNesting();
                const len_u32: u32 = @intCast(func.shuffle_indices.items.len - start_u32);
                extra = .{ .shuffle_mask = .{ .start = start_u32, .len = len_u32 } };
            },
            .vload_masked, .vstore_masked => {
                const a = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, a);
                _ = try self.expect(.comma, "','");
                const b = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, b);
                _ = try self.expect(.comma, "','");
                const c = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 2);
                try operands.append(self.ctx.allocator, c);
                extra = .{ .mem_attrs = try self.parseMemAttrs(false) };
            },
            .gather, .scatter => {
                const a = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, a);
                _ = try self.expect(.comma, "','");
                const b = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, b);
                _ = try self.expect(.comma, "','");
                const c = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 2);
                try operands.append(self.ctx.allocator, c);
                _ = try self.expect(.comma, "','");
                const d = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 3);
                try operands.append(self.ctx.allocator, d);
                extra = .{ .mem_attrs = try self.parseMemAttrs(false) };
            },
            .call => {
                const callee_tok = try self.expect(.global_id, "@callee");
                extra = .{ .symbol = try self.mod.internSymbol(callee_tok.lexeme) };
                const lp = try self.expect(.l_paren, "'('");
                try self.enterNesting(lp.span);
                if (self.peek().kind != .r_paren) {
                    while (true) {
                        try self.parseVarargType(&varargs);
                        const arg = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, operands.items.len);
                        try operands.append(self.ctx.allocator, arg);
                        if (self.peek().kind == .comma) {
                            _ = self.advance();
                        } else break;
                    }
                }
                _ = try self.expect(.r_paren, "')'");
                self.leaveNesting();
            },
            .call_indirect => {
                const callee_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, callee_op);
                const lp = try self.expect(.l_paren, "'('");
                try self.enterNesting(lp.span);
                if (self.peek().kind != .r_paren) {
                    while (true) {
                        try self.parseVarargType(&varargs);
                        const arg = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, operands.items.len);
                        try operands.append(self.ctx.allocator, arg);
                        if (self.peek().kind == .comma) {
                            _ = self.advance();
                        } else break;
                    }
                }
                _ = try self.expect(.r_paren, "')'");
                self.leaveNesting();
            },
            .jump => {
                const edge = try self.parseEdge(func, block_map, value_map, pending_refs);
                extra = .{ .jump = edge };
            },
            .branch => {
                const cond = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, cond);
                _ = try self.expect(.comma, "','");
                const then_edge = try self.parseEdge(func, block_map, value_map, pending_refs);
                _ = try self.expect(.comma, "','");
                const else_edge = try self.parseEdge(func, block_map, value_map, pending_refs);
                extra = .{ .branch = .{ .then_edge = then_edge, .else_edge = else_edge } };
            },
            .switch_term => {
                const scrutinee = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, scrutinee);
                _ = try self.expect(.comma, "','");
                const default_edge = try self.parseEdge(func, block_map, value_map, pending_refs);
                _ = try self.expect(.comma, "','");
                const lb = try self.expect(.l_bracket, "'['");
                try self.enterNesting(lb.span);

                var cases: std.ArrayList(module_mod.SwitchCase) = .empty;
                defer cases.deinit(self.ctx.allocator);

                if (self.peek().kind != .r_bracket) {
                    while (true) {
                        const case_lit = try self.parseLiteral();
                        _ = try self.expect(.colon, "':'");
                        const case_edge = try self.parseEdge(func, block_map, value_map, pending_refs);
                        try cases.append(self.ctx.allocator, .{ .value = case_lit, .edge = case_edge });
                        if (self.peek().kind == .comma) {
                            _ = self.advance();
                        } else break;
                    }
                }
                _ = try self.expect(.r_bracket, "']'");
                self.leaveNesting();
                const cases_span = try func.appendSwitchCases(self.ctx.allocator, cases.items);
                extra = .{ .switch_data = .{ .default_edge = default_edge, .cases = cases_span } };
            },
            .ret => {
                if (self.peek().kind != .r_brace and self.peek().kind != .l_bracket and !self.atBlockHeader() and self.peek().kind != .eof) {
                    // Parse return operands if on an operand start (ident/local_id/literal).
                    while (true) {
                        const rv = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, operands.items.len);
                        try operands.append(self.ctx.allocator, rv);
                        if (self.peek().kind == .comma) {
                            _ = self.advance();
                        } else break;
                    }
                }
            },
            .trap => {
                const code_tok = try self.expect(.ident, "trap code");
                extra = .{ .trap_code = try self.mod.internSymbol(code_tok.lexeme) };
            },
            .atomic_load => {
                const ptr_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, ptr_op);
                extra = .{ .atomic_attrs = try self.parseAtomicAttrs(false, true) };
            },
            .atomic_store, .atomic_rmw => {
                const ptr_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, ptr_op);
                _ = try self.expect(.comma, "','");
                const val_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, val_op);
                extra = .{ .atomic_attrs = try self.parseAtomicAttrs(false, true) };
            },
            .atomic_cmpxchg => {
                const ptr_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 0);
                try operands.append(self.ctx.allocator, ptr_op);
                _ = try self.expect(.comma, "','");
                const exp_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 1);
                try operands.append(self.ctx.allocator, exp_op);
                _ = try self.expect(.comma, "','");
                const des_op = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, 2);
                try operands.append(self.ctx.allocator, des_op);
                extra = .{ .atomic_attrs = try self.parseAtomicAttrs(true, true) };
            },
            .fence => {
                extra = .{ .atomic_attrs = try self.parseAtomicAttrs(false, false) };
            },
        }

        switch (meta.syntax) {
            // Their own attribute lists take `loc` too.
            .stackalloc, .load, .store, .vload_masked, .vstore_masked, .gather, .scatter, .atomic_load, .atomic_store, .atomic_rmw, .atomic_cmpxchg, .fence => {},
            else => if (self.peek().kind == .l_bracket) {
                _ = self.advance();
                var attr_tok = try self.expect(.ident, "'loc'");
                if ((meta.syntax == .call or meta.syntax == .call_indirect) and std.mem.eql(u8, attr_tok.lexeme, "roots")) {
                    if (tail) return self.fail("HIR-E009", error.SyntaxError, attr_tok.span, "a tail call leaves no frame that could hold 'roots'", .{});
                    const first = operands.items.len;
                    const lp = try self.expect(.l_paren, "'('");
                    try self.enterNesting(lp.span);
                    while (self.peek().kind != .r_paren) {
                        const root = try self.parseOperand(value_map, pending_refs, .rich_operand, base_op_idx, operands.items.len);
                        try operands.append(self.ctx.allocator, root);
                        if (self.peek().kind != .comma) break;
                        _ = self.advance();
                    }
                    _ = try self.expect(.r_paren, "')'");
                    self.leaveNesting();
                    n_roots = operands.items.len - first;
                    if (self.peek().kind == .comma) {
                        _ = self.advance();
                        attr_tok = try self.expect(.ident, "'loc'");
                    }
                }
                if (n_roots == null or !std.mem.eql(u8, attr_tok.lexeme, "roots")) {
                    if (!std.mem.eql(u8, attr_tok.lexeme, "loc")) return self.fail("HIR-E009", error.SyntaxError, attr_tok.span, "unknown attribute '{s}'", .{attr_tok.lexeme});
                    try self.parseLoc(attr_tok, &self.inst_loc, self.func_file);
                }
                _ = try self.expect(.r_bracket, "']'");
            },
        }
        start_span.loc = self.inst_loc;

        // Placeholder result types (resolved in F04 verifier; parser sets explicit_ty when present, else i64/bool/ptr placeholder?
        // Wait: preserve explicit_ty if present, and for bool-producing compares/class ops record bool_id, else void/i64?
        // Actually `Value.ty` must be a valid non-void value type in `Function.appendRichInst`! Let's determine exact known result type where static (e.g. icmp/fcmp/ptrcmp/fis*/fsignbit/inttobool -> bool_id, addr -> ptr_host_id, explicit_ty -> explicit_ty, else i64_id as temporary inferred-type slot until F04 resolves!).
        var res_types: std.ArrayList(ids.TypeId) = .empty;
        defer res_types.deinit(self.ctx.allocator);
        var res_syms: std.ArrayList(ids.SymbolId) = .empty;
        defer res_syms.deinit(self.ctx.allocator);

        for (result_names_raw.items, 0..) |r_tok, r_idx| {
            const sym = try self.mod.internSymbol(r_tok.lexeme);
            try res_syms.append(self.ctx.allocator, sym);
            const r_ty: ids.TypeId = if (meta.result_count == .two and r_idx == 1)
                types.TypePool.bool_id
            else if (meta.family == .int_cmp or meta.family == .fp_cmp or meta.family == .fp_class or
                split_op.op == .inttobool or
                meta.op == .ptrcmp_eq or meta.op == .ptrcmp_ne or meta.op == .ptrcmp_lt or
                meta.op == .ptrcmp_le or meta.op == .ptrcmp_gt or meta.op == .ptrcmp_ge)
                types.TypePool.bool_id
            else if (meta.has_type_param and !ids.TypeId.eql(explicit_ty, types.TypePool.void_id))
                if (meta.op == .stackalloc or meta.op == .fieldaddr) types.TypePool.ptr_host_id else explicit_ty
            else if (meta.op == .addr)
                types.TypePool.ptr_host_id
            else
                types.TypePool.i64_id;
            try res_types.append(self.ctx.allocator, r_ty);
        }

        if (tail) try res_types.appendNTimes(self.ctx.allocator, types.TypePool.i64_id, func.result_types.items.len);
        if (tail) try res_syms.appendNTimes(self.ctx.allocator, .invalid, func.result_types.items.len);
        if (n_roots) |n| {
            explicit_ty = try self.mod.types.internSafepoint(varargs.items, &.{}, n);
        } else if (tail or varargs.items.len > 0) explicit_ty = try self.mod.types.internVarargs(varargs.items, &.{}, tail);
        const inst_id = try func.appendRichInst(
            self.ctx.allocator,
            blk_id,
            @backingInt(split_op.op),
            explicit_ty,
            operands.items,
            res_types.items,
            res_syms.items,
            extra,
            start_span,
            true,
            &self.mod.types,
            self.ctx.limits,
        );
        const created_results = func.instResults(inst_id).?;
        if (tail) {
            operands.clearRetainingCapacity();
            for (created_results) |v| try operands.append(self.ctx.allocator, .{ .value = v });
            _ = try func.appendRichInst(self.ctx.allocator, blk_id, opcodes.info(.ret).id, types.TypePool.void_id, operands.items, &.{}, &.{}, .none, start_span, true, &self.mod.types, self.ctx.limits);
            return true;
        }
        for (result_names_raw.items, created_results) |r_tok, val_id| {
            try value_map.put(self.ctx.allocator, r_tok.lexeme, val_id);
        }

        return meta.is_terminator;
    }

    fn parseModule(self: *Parser) ParseError!void {
        try self.parseHeader();
        while (self.peek().kind != .eof) {
            try self.parseDecl();
        }
        if (self.unknown_file) |u| {
            // Declared behind its first use, or never; then all others are looked at too.
            for (self.mod.locs.items) |l| if (!self.mod.hasFile(l.file))
                return self.fail("HIR-E008", error.UndefinedSymbol, if (l.file == u.number) u.span else null, "undeclared file {d}", .{l.file});
        }
        try module_mod.trimList(&self.mod.functions, self.ctx.allocator);
    }
};

const limit_text = "resource limit {s} ({d}) exceeded";

/// Parses textual HIR into a new `Module` owned by `ctx`, recording diagnostics on `diags`.
pub fn parse(ctx: *context.Context, source: []const u8, diags: *diag.DiagnosticBag) ParseError!module_mod.Module {
    if (source.len > ctx.limits.max_input_bytes) {
        diags.addError(
            "HIR-E001",
            .{ .start = 0, .end = 0, .line = 1, .col = 1 },
            "input size {d} exceeds max_input_bytes ({d})",
            .{ source.len, ctx.limits.max_input_bytes },
        ) catch return error.OutOfMemory;
        return error.ResourceLimitExceeded;
    }

    var mod = module_mod.Module.init(ctx) catch |err| {
        // Only the built-in types are in it.
        if (err == error.ResourceLimitExceeded) try diags.addError("HIR-E010", null, limit_text, .{ "max_types", ctx.limits.max_types });
        return err;
    };
    errdefer mod.deinit();

    var parser = Parser.init(ctx, &mod, diags, source);
    defer parser.deinit();

    parser.parseModule() catch |err| {
        if (err == error.OutOfMemory) return err;
        if (parser.lexicalError()) |tok| return parser.reportInvalid(tok);
        if (diags.count() == 0) switch (err) {
            // The structure that refused to grow knows why, not the place in the grammar.
            error.ResourceLimitExceeded => if (mod.limitHit()) |l| {
                try diags.add("HIR-E010", .@"error", parser.cur.span, parser.cur_func_name, parser.cur_block_name, limit_text, .{ @tagName(l), ctx.limits.get(l) });
            },
            error.IdOverflow => try diags.add("HIR-E010", .@"error", parser.cur.span, parser.cur_func_name, parser.cur_block_name, "the module has more than 32-bit numbers can count", .{}),
            else => {},
        };
        return err;
    };
    if (parser.first_invalid) |tok| return parser.reportInvalid(tok);

    return mod;
}

fn expectParseError(source: []const u8, err: ParseError, code: []const u8, message: []const u8, line: u32, col: u32) !void {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    try std.testing.expectError(err, parse(&ctx, source, &diags));
    try std.testing.expectEqual(@as(usize, 1), diags.count());
    const d = diags.items.items[0];
    try std.testing.expectEqualStrings(code, d.code);
    try std.testing.expectEqualStrings(message, d.message);
    try std.testing.expectEqual(line, d.span.?.line);
    try std.testing.expectEqual(col, d.span.?.col);
}

test "streaming parser: an invalid token anywhere is the only diagnostic, whatever fails first" {
    const head = "hir 0.1\nmodule @m\n";
    // Before, inside and long after an unrelated error; and in otherwise valid source.
    try expectParseError(head ++ "?\n", error.SyntaxError, "HIR-E005", "invalid token '?'", 3, 1);
    try expectParseError(head ++ "func @f() -> i32 {\na:\n    %x = nosuch 1\n    ret 0\n}\nfunc @g() -> void {\nb:\n    ret\n}\n  ?\n", error.SyntaxError, "HIR-E005", "invalid token '?'", 12, 3);
    try expectParseError(head ++ "func @f() -> void {\na:\n    ret\na:\n    ret\n}\n?", error.SyntaxError, "HIR-E005", "invalid token '?'", 9, 1);
    try expectParseError(head ++ "func @f() -> void {\na:\n    ret\n}\n? ?", error.SyntaxError, "HIR-E005", "invalid token '?'", 7, 1);
    // Without one the first parse error is reported as is.
    try expectParseError(head ++ "func @f() -> void {\na:\n    ret\na:\n    ret\n}\n", error.DuplicateSymbol, "HIR-E007", "duplicate block label 'a'", 6, 1);
    try expectParseError(head ++ "func @f() -> void {\na:\n    ret\n", error.SyntaxError, "HIR-E005", "unexpected instruction after block terminator", 6, 1);
    // A label needs brace depth 1, and its own closing parenthesis before the colon.
    try expectParseError(head ++ "func @f() -> void {\na:\n    ret\n{ a: }\n}\n", error.SyntaxError, "HIR-E005", "expected literal, found '{'", 6, 1);
    try expectParseError(head ++ "func @f() -> void {\na:\n    ret\na((1) 2):\n    ret\n}\n", error.DuplicateSymbol, "HIR-E007", "duplicate block label 'a'", 6, 1);
}

test "streaming parser: labels are told apart from edges, calls and switch cases" {
    const src =
        \\hir 0.1
        \\module @labels
        \\func @f(%x: i32, %c: bool) -> i32 {
        \\entry:
        \\    switch %x, other(%x), [1: one, 2: two(%x, 7)]
        \\one:
        \\    jump two(%x, 1)
        \\two(%a: i32, %b: i32):
        \\    %s = add %a, %b
        \\    branch %c, other(%s), one
        \\other(%r: i32):
        \\    ret %r
        \\}
        \\func @g() -> void {
        \\one:
        \\    ret
        \\}
        \\
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parse(&ctx, src, &diags);
    defer mod.deinit();
    const names = [_][]const []const u8{ &.{ "entry", "one", "two", "other" }, &.{"one"} };
    for (mod.functions.items, names) |*func, want| {
        try std.testing.expectEqual(want.len, func.block_names.items.len);
        for (func.block_names.items, want) |sym, name| try std.testing.expectEqualStrings(name, mod.symbols.resolve(sym).?);
    }
    try std.testing.expectEqual(@as(usize, 2), mod.functions.items[0].blocks.items[2].params.items.len);
}

/// Live and peak heap bytes requested through it (test support).
const PeakAllocator = struct {
    child: std.mem.Allocator,
    live: usize = 0,
    peak: usize = 0,

    fn allocator(self: *PeakAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }
    fn account(self: *PeakAllocator, old: usize, new: usize) void {
        self.live = self.live - old + new;
        self.peak = @max(self.peak, self.live);
    }
    fn alloc(p: *anyopaque, len: usize, al: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *PeakAllocator = @ptrCast(@alignCast(p));
        const r = self.child.rawAlloc(len, al, ra) orelse return null;
        self.account(0, len);
        return r;
    }
    fn resize(p: *anyopaque, m: []u8, al: std.mem.Alignment, len: usize, ra: usize) bool {
        const self: *PeakAllocator = @ptrCast(@alignCast(p));
        if (!self.child.rawResize(m, al, len, ra)) return false;
        self.account(m.len, len);
        return true;
    }
    fn remap(p: *anyopaque, m: []u8, al: std.mem.Alignment, len: usize, ra: usize) ?[*]u8 {
        const self: *PeakAllocator = @ptrCast(@alignCast(p));
        const r = self.child.rawRemap(m, al, len, ra) orelse return null;
        self.account(m.len, len);
        return r;
    }
    fn free(p: *anyopaque, m: []u8, al: std.mem.Alignment, ra: usize) void {
        const self: *PeakAllocator = @ptrCast(@alignCast(p));
        self.child.rawFree(m, al, ra);
        self.account(m.len, 0);
    }
};

test "streaming parser: peak heap is a small multiple of the source and the module holds no slack" {
    const gpa = std.testing.allocator;
    var src: std.Io.Writer.Allocating = .init(gpa);
    defer src.deinit();
    try src.writer.writeAll("hir 0.1\nmodule @scale\n");
    for (0..200) |i| try src.writer.print(
        \\func @f{d}(%n: i64, %p: ptr<host>) -> i64 {{
        \\entry:
        \\    jump head(0, 0)
        \\head(%i: i64, %acc: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %addr = ptrindex.i64 %p, %i
        \\    %v = load.i64 %addr [align(8)]
        \\    %t = mul %v, {d}
        \\    %acc2 = add %acc, %t
        \\    %i2 = add %i, 1
        \\    jump head(%i2, %acc2)
        \\done:
        \\    ret %acc
        \\}}
        \\
    , .{ i, i + 3 });

    var counting: PeakAllocator = .{ .child = gpa };
    var ctx = context.Context.init(counting.allocator(), .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(gpa, 16);
    defer diags.deinit();
    var mod = try parse(&ctx, src.written(), &diags);
    defer mod.deinit();
    try std.testing.expectEqual(@as(usize, 24), @sizeOf(module_mod.Operand));
    // This input is denser (fewer bytes per instruction) than the `bench-scale` modules. Keeping every
    // token and the growth slack cost 27x.
    try std.testing.expect(counting.peak <= 8 * src.written().len);
    // Memory needed only while parsing (mostly the growing function list) is a small part of it.
    try std.testing.expect(counting.peak - counting.live <= counting.live / 10);
    for (mod.functions.items) |*func| try std.testing.expect(!func.hasSlack());
}

test "every limit on a module names itself and its value" {
    const Limit = @import("../core/limits.zig").Limit;
    const head = "hir 0.1\nmodule @m\n";
    const body = head ++ "func @f(%a: i64, %b: i64) -> i64 {\ne:\n    %c = add %a, %b\n    jump x(%c)\nx(%d: i64):\n    ret %d\n}\nextern func @g(%a: i64) -> void\n";
    for ([_]struct { Limit, u32, []const u8 }{
        .{ .max_input_bytes, 9, body },
        .{ .max_nesting_depth, 1, head ++ "type @T = array<2, array<2, i8>>\n" },
        .{ .max_types, 3, body },
        .{ .max_types, 20, head ++ "type @T = struct<array<2, i8>, array<3, i8>, array<4, i8>, array<5, i8>, array<6, i8>, array<7, i8>>\n" },
        .{ .max_symbols, 4, body },
        .{ .max_functions, 1, body },
        .{ .max_blocks_per_func, 1, body },
        .{ .max_insts_per_func, 2, body },
        .{ .max_values_per_func, 1, body },
        .{ .max_values_per_func, 2, body },
        .{ .max_values_per_func, 3, body },
        .{ .max_vector_lanes, 4, head ++ "type @T = vec<8, i8>\n" },
        .{ .max_aggregate_fields, 2, head ++ "type @T = struct<i8, i8, i8>\n" },
        .{ .max_aggregate_fields, 1, body },
    }) |case| {
        const limit, const value, const source = case;
        errdefer std.debug.print("{s} = {d}\n", .{ @tagName(limit), value });
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        try std.testing.expect(ctx.limits.set(limit, value));
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        try std.testing.expectError(error.ResourceLimitExceeded, parse(&ctx, source, &diags));
        try std.testing.expectEqual(@as(usize, 1), diags.count());
        var text: [32]u8 = undefined;
        const want = try std.fmt.bufPrint(&text, "{s} ({d})", .{ @tagName(limit), value });
        try std.testing.expect(std.mem.indexOf(u8, diags.items.items[0].message, want) != null);
    }
}
