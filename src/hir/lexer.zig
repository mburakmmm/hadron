const std = @import("std");
const diag = @import("../core/diag.zig");

pub const TokenKind = enum {
    ident,
    global_id,
    local_id,
    int_lit,
    float_lit,
    string_lit,
    l_paren,
    r_paren,
    l_brace,
    r_brace,
    l_bracket,
    r_bracket,
    l_angle,
    r_angle,
    comma,
    colon,
    equal,
    arrow,
    minus,
    dot,
    ellipsis,
    eof,
    invalid,
};

pub const Token = struct {
    kind: TokenKind,
    lexeme: []const u8,
    span: diag.SourceSpan,
};

pub const Lexer = struct {
    source: []const u8,
    pos: usize = 0,
    line: u32 = 1,
    col: u32 = 1,

    pub fn init(source: []const u8) Lexer {
        return .{ .source = source };
    }

    fn isIdentStart(c: u8) bool {
        return std.ascii.isAlphabetic(c) or c == '_';
    }

    fn isIdentContinue(c: u8) bool {
        return std.ascii.isAlphanumeric(c) or c == '_' or c == '.' or c == '$';
    }

    fn advanceChar(self: *Lexer) u8 {
        const c = self.source[self.pos];
        self.pos += 1;
        if (c == '\n') {
            self.line += 1;
            self.col = 1;
        } else {
            self.col += 1;
        }
        return c;
    }

    fn skipWhitespaceAndComments(self: *Lexer) void {
        while (self.pos < self.source.len) {
            const c = self.source[self.pos];
            if (c == ' ' or c == '\t' or c == '\r' or c == '\n') {
                _ = self.advanceChar();
            } else if (c == ';') {
                while (self.pos < self.source.len and self.source[self.pos] != '\n') {
                    _ = self.advanceChar();
                }
            } else {
                break;
            }
        }
    }

    fn scanIdent(self: *Lexer) []const u8 {
        const start = self.pos;
        _ = self.advanceChar();
        while (self.pos < self.source.len) {
            const c = self.source[self.pos];
            if (c == '.') {
                // Stop before trailing `.` if not followed by identifier char (e.g. `const.@Pair`).
                if (self.pos + 1 >= self.source.len) break;
                const next_c = self.source[self.pos + 1];
                if (!std.ascii.isAlphanumeric(next_c) and next_c != '_' and next_c != '$') break;
            } else if (!isIdentContinue(c)) {
                break;
            }
            _ = self.advanceChar();
        }
        return self.source[start..self.pos];
    }

    fn scanNumber(self: *Lexer, start_pos: usize, start_line: u32, start_col: u32) Token {
        if (self.pos + 1 < self.source.len and self.source[self.pos] == '0' and
            (self.source[self.pos + 1] == 'x' or self.source[self.pos + 1] == 'X'))
        {
            _ = self.advanceChar();
            _ = self.advanceChar();
            const hex_start = self.pos;
            while (self.pos < self.source.len and std.ascii.isHex(self.source[self.pos])) {
                _ = self.advanceChar();
            }
            if (self.pos == hex_start) {
                return .{
                    .kind = .invalid,
                    .lexeme = self.source[start_pos..self.pos],
                    .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
                };
            }
            return .{
                .kind = .int_lit,
                .lexeme = self.source[start_pos..self.pos],
                .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
            };
        }

        while (self.pos < self.source.len and std.ascii.isDigit(self.source[self.pos])) {
            _ = self.advanceChar();
        }

        var is_float = false;
        if (self.pos + 1 < self.source.len and self.source[self.pos] == '.' and std.ascii.isDigit(self.source[self.pos + 1])) {
            is_float = true;
            _ = self.advanceChar();
            while (self.pos < self.source.len and std.ascii.isDigit(self.source[self.pos])) {
                _ = self.advanceChar();
            }
        }

        if (self.pos < self.source.len and (self.source[self.pos] == 'e' or self.source[self.pos] == 'E')) {
            is_float = true;
            _ = self.advanceChar();
            if (self.pos < self.source.len and (self.source[self.pos] == '+' or self.source[self.pos] == '-')) {
                _ = self.advanceChar();
            }
            const exp_start = self.pos;
            while (self.pos < self.source.len and std.ascii.isDigit(self.source[self.pos])) {
                _ = self.advanceChar();
            }
            if (self.pos == exp_start) {
                return .{
                    .kind = .invalid,
                    .lexeme = self.source[start_pos..self.pos],
                    .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
                };
            }
        }

        // Reject malformed trailing identifier chars attached to numbers (e.g. `123abc`).
        if (self.pos < self.source.len and isIdentStart(self.source[self.pos])) {
            while (self.pos < self.source.len and isIdentContinue(self.source[self.pos])) {
                _ = self.advanceChar();
            }
            return .{
                .kind = .invalid,
                .lexeme = self.source[start_pos..self.pos],
                .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
            };
        }

        return .{
            .kind = if (is_float) .float_lit else .int_lit,
            .lexeme = self.source[start_pos..self.pos],
            .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
        };
    }

    pub fn next(self: *Lexer) Token {
        self.skipWhitespaceAndComments();
        if (self.pos >= self.source.len) {
            return .{
                .kind = .eof,
                .lexeme = "",
                .span = .{ .start = @intCast(self.pos), .end = @intCast(self.pos), .line = self.line, .col = self.col },
            };
        }

        const start_pos = self.pos;
        const start_line = self.line;
        const start_col = self.col;
        const c = self.source[self.pos];

        switch (c) {
            '(' => {
                _ = self.advanceChar();
                return .{ .kind = .l_paren, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            ')' => {
                _ = self.advanceChar();
                return .{ .kind = .r_paren, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '{' => {
                _ = self.advanceChar();
                return .{ .kind = .l_brace, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '}' => {
                _ = self.advanceChar();
                return .{ .kind = .r_brace, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '[' => {
                _ = self.advanceChar();
                return .{ .kind = .l_bracket, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            ']' => {
                _ = self.advanceChar();
                return .{ .kind = .r_bracket, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '<' => {
                _ = self.advanceChar();
                return .{ .kind = .l_angle, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '>' => {
                _ = self.advanceChar();
                return .{ .kind = .r_angle, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            ',' => {
                _ = self.advanceChar();
                return .{ .kind = .comma, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            ':' => {
                _ = self.advanceChar();
                return .{ .kind = .colon, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '=' => {
                _ = self.advanceChar();
                return .{ .kind = .equal, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '.' => {
                if (self.pos + 2 < self.source.len and self.source[self.pos + 1] == '.' and self.source[self.pos + 2] == '.') {
                    _ = self.advanceChar();
                    _ = self.advanceChar();
                    _ = self.advanceChar();
                    return .{ .kind = .ellipsis, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
                }
                _ = self.advanceChar();
                return .{ .kind = .dot, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '-' => {
                if (self.pos + 1 < self.source.len and self.source[self.pos + 1] == '>') {
                    _ = self.advanceChar();
                    _ = self.advanceChar();
                    return .{ .kind = .arrow, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
                }
                _ = self.advanceChar();
                if (self.pos < self.source.len and std.ascii.isDigit(self.source[self.pos])) {
                    return self.scanNumber(start_pos, start_line, start_col);
                }
                return .{ .kind = .minus, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '@', '%' => |sigil| {
                _ = self.advanceChar();
                if (self.pos >= self.source.len or !isIdentStart(self.source[self.pos])) {
                    return .{ .kind = .invalid, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
                }
                const name = self.scanIdent();
                return .{
                    .kind = if (sigil == '@') .global_id else .local_id,
                    .lexeme = name,
                    .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
                };
            },
            '"' => {
                _ = self.advanceChar();
                const content_start = self.pos;
                while (self.pos < self.source.len) {
                    const ch = self.source[self.pos];
                    if (ch == '"') {
                        const content = self.source[content_start..self.pos];
                        _ = self.advanceChar();
                        return .{
                            .kind = .string_lit,
                            .lexeme = content,
                            .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
                        };
                    }
                    if (ch == '\\') {
                        _ = self.advanceChar();
                        if (self.pos >= self.source.len) break;
                    } else if (ch == '\n' or ch == '\r') {
                        break;
                    }
                    _ = self.advanceChar();
                }
                return .{ .kind = .invalid, .lexeme = self.source[start_pos..self.pos], .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col } };
            },
            '0'...'9' => return self.scanNumber(start_pos, start_line, start_col),
            else => {
                if (isIdentStart(c)) {
                    const ident = self.scanIdent();
                    return .{
                        .kind = .ident,
                        .lexeme = ident,
                        .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
                    };
                }
                _ = self.advanceChar();
                return .{
                    .kind = .invalid,
                    .lexeme = self.source[start_pos..self.pos],
                    .span = .{ .start = @intCast(start_pos), .end = @intCast(self.pos), .line = start_line, .col = start_col },
                };
            },
        }
    }
};

test "lexer scans tokens, comments, and spans" {
    const src =
        \\hir 0.1 ; version header
        \\module @example
        \\func @sum(%n: i64) -> i64 {
        \\entry:
        \\    %r = const.i32 -0x10
        \\    ret %r
        \\}
    ;
    var lex = Lexer.init(src);
    var kinds: [32]TokenKind = undefined;
    var count: usize = 0;
    while (count < kinds.len) : (count += 1) {
        const tok = lex.next();
        kinds[count] = tok.kind;
        if (tok.kind == .eof) break;
    }

    try std.testing.expectEqual(TokenKind.ident, kinds[0]);
    try std.testing.expectEqual(TokenKind.float_lit, kinds[1]);
    try std.testing.expectEqual(TokenKind.ident, kinds[2]);
    try std.testing.expectEqual(TokenKind.global_id, kinds[3]);

    var lex2 = Lexer.init("const.@Pair");
    const t0 = lex2.next();
    const t1 = lex2.next();
    const t2 = lex2.next();
    try std.testing.expectEqualStrings("const", t0.lexeme);
    try std.testing.expectEqual(TokenKind.dot, t1.kind);
    try std.testing.expectEqual(TokenKind.global_id, t2.kind);
    try std.testing.expectEqualStrings("Pair", t2.lexeme);
}
