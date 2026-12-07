const std = @import("std");

const tree = @import("lexertree.zig");
const err = @import("../err.zig");

pub const Error = error{
    OutOfMemory,
    UnknownKeyword,
};

/// Stores a token tag and the lexeme it represents.
pub const Token = struct {
    lexeme: []u8,
    tag: Tag,
    line: usize,
    col: usize,

    /// Tags that represent token type
    pub const Tag = enum {
        //control
        eof,
        invalid,
        identifier,

        //literals
        literal_int,
        literal_float,
        literal_char,
        literal_string,
        literal_bool,

        //keywords
        kw_fn,
        kw_type,
        kw_enum,
        kw_struct,
        kw_alias,
        kw_opaque,
        kw_var,
        kw_mut,
        kw_if,
        kw_switch,
        kw_while,
        kw_for,
        kw_break,
        kw_continue,
        kw_return,
        kw_defer,
        kw_errdefer,
        kw_try,
        kw_catch,
        kw_throw,
        kw_is,
        kw_as,
        kw_pub,
        kw_import,
        kw_override,
        kw_and,
        kw_or,

        //punctuation
        paren_l, // (
        paren_r, // )
        brace_l, // {
        brace_r, // }
        bracket_l, // [
        bracket_r, // ]
        comma, // ,
        colon, // :
        semicolon, // ;
        dot, // .
        pipe, // | (can also mean bitwise or)

        //operators
        assign, // =
        not, // !
        star, // *
        plus, // +
        minus, // -
        divide, // /
        mod, // %
        less, // <
        greater, // >
        less_or_equal, // <=
        greater_or_equal, // >=
        equals, // ==
        not_equals, // !=
        reference, // &
        optional, // ?
        range, // ..
        plus_assign, // +=
        minus_assign, // -=
        multiply_assign, // *=
        divide_assign, // /=
        mod_assign, // %=

        pub fn getLabel(self: Tag) []const u8 {
            return switch (self) {
                .eof => "End Of File",
                .identifier => "Identifier",
                .literal_int => "Integer Literal",
                .literal_char => "Char Literal",
                .literal_string => "String Literal",
                .literal_bool => "Boolean Literal",
                .kw_fn => "fn",
                .kw_type => "type",
                .kw_enum => "enum",
                .kw_struct => "struct",
                .kw_alias => "alias",
                .kw_opaque => "opaque",
                .kw_var => "var",
                .kw_mut => "mut",
                .kw_if => "if",
                .kw_switch => "switch",
                .kw_while => "while",
                .kw_for => "for",
                .kw_break => "break",
                .kw_continue => "continue",
                .kw_return => "return",
                .kw_defer => "defer",
                .kw_errdefer => "errdefer",
                .kw_try => "try",
                .kw_catch => "catch",
                .kw_throw => "throw",
                .kw_is => "is",
                .kw_as => "as",
                .kw_pub => "pub",
                .kw_import => "import",
                .kw_override => "override",
                .kw_and => "and",
                .kw_or => "or",
                .paren_l => "(",
                .paren_r => ")",
                .brace_l => "{",
                .brace_r => "}",
                .bracket_l => "[",
                .bracket_r => "]",
                .comma => ",",
                .colon => ":",
                .semicolon => ";",
                .dot => ".",
                .pipe => "|",
                .assign => "=",
                .not => "!",
                .star => "*",
                .plus => "+",
                .minus => "-",
                .divide => "/",
                .mod => "%",
                .less => "<",
                .greater => ">",
                .less_or_equal => "-=",
                .greater_or_equal => ">=",
                .equals => "==",
                .not_equals => "!=",
                .reference => "&",
                .optional => "?",
                .range => "..",
                .plus_assign => "+=",
                .minus_assign => "-=",
                .multiply_assign => "*=",
                .divide_assign => "/=",
                .mod_assign => "%=",
                else => "Invalid",
            };
        }
    };
};

pub const Lexer = struct {
    source: []u8,
    index: usize,
    line: usize,
    col: usize,
    allocator: std.mem.Allocator,

    pub fn init(source: []u8, allocator: std.mem.Allocator) Lexer {
        return Lexer{
            .source = source,
            .index = 0,
            .line = 1,
            .col = 1,
            .allocator = allocator,
        };
    }

    pub fn next(self: *Lexer) Error!Token {
        self.skip();

        if (self.index >= self.source.len) {
            //end of file token
            return Token{ .tag = .eof, .lexeme = self.source[self.source.len..self.source.len], .line = self.line, .col = self.col };
        }

        const start = self.index;
        const start_col = self.col;
        const start_line = self.line;
        const char = self.source[start];
        switch (char) {
            '(' => {
                self.advance();
                return Token{ .tag = .paren_l, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            ')' => {
                self.advance();
                return Token{ .tag = .paren_r, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '{' => {
                self.advance();
                return Token{ .tag = .brace_l, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '}' => {
                self.advance();
                return Token{ .tag = .brace_r, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '[' => {
                self.advance();
                return Token{ .tag = .bracket_l, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            ']' => {
                self.advance();
                return Token{ .tag = .bracket_r, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            ',' => {
                self.advance();
                return Token{ .tag = .comma, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            ':' => {
                self.advance();
                return Token{ .tag = .colon, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            ';' => {
                self.advance();
                return Token{ .tag = .semicolon, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '|' => {
                self.advance();
                return Token{ .tag = .pipe, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },

            '=' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .equals, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .assign, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '!' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .not_equals, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .not, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '*' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .multiply_assign, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .star, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '+' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .plus_assign, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .plus, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '-' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .minus_assign, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .minus, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '/' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .divide_assign, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .divide, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '%' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .mod_assign, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .mod, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '<' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .less_or_equal, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .less, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '>' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '=') {
                    self.advance();
                    return Token{ .tag = .greater_or_equal, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .greater, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '&' => {
                self.advance();
                return Token{ .tag = .reference, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '?' => {
                self.advance();
                return Token{ .tag = .optional, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
            '.' => {
                self.advance();
                if (self.index < self.source.len and self.source[self.index] == '.') {
                    self.advance();
                    return Token{ .tag = .range, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
                }
                return Token{ .tag = .dot, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },

            '"' => { //string literal
                const lit_start = self.index;
                self.advance();

                while (self.index < self.source.len and self.source[self.index] != '"') {
                    if (self.source[self.index] == '\\' and self.index + 1 < self.source.len) {
                        self.advance();
                        if (self.source[self.index] == '\n') {
                            self.line += 1;
                            self.col = 1;
                        }
                        self.advance();
                        continue;
                    }
                    if (self.source[self.index] == '\n') {
                        self.line += 1;
                        self.col = 1;
                    }
                    self.advance();
                }
                var lexeme: []u8 = undefined;

                if (self.index == self.source.len) {
                    return Token{ .tag = .invalid, .lexeme = lexeme, .line = start_line, .col = start_col };
                } else {
                    lexeme = self.source[lit_start .. self.index + 1]; //include closing quote
                }

                defer self.advance();

                return Token{ .tag = .literal_string, .lexeme = lexeme, .line = start_line, .col = start_col };
            },
            '\'' => { //char literal
                const lit_start = self.index;
                self.advance();

                while (self.index < self.source.len and self.source[self.index] != '\'') {
                    if (self.source[self.index] == '\\' and self.index + 1 < self.source.len) {
                        self.advance();
                        if (self.source[self.index] == '\n') {
                            self.line += 1;
                            self.col = 1;
                        }
                        self.advance();
                        continue;
                    }
                    if (self.source[self.index] == '\n') {
                        self.line += 1;
                        self.col = 1;
                    }
                    self.advance();
                }
                var lexeme: []u8 = undefined;

                if (self.index == self.source.len) {
                    return Token{ .tag = .invalid, .lexeme = lexeme, .line = start_line, .col = start_col };
                } else {
                    lexeme = self.source[lit_start .. self.index + 1]; //include closing quote
                }

                defer self.advance();

                return Token{ .tag = .literal_char, .lexeme = lexeme, .line = start_line, .col = start_col };
            },
            '0'...'9' => { //number literal
                const lit_start = self.index;
                while (self.index < self.source.len and isNumeric(self.source[self.index])) {
                    self.advance();
                }

                //check if next char is dot, disallow .. since that is a range
                if (self.index < self.source.len and self.source[self.index] == '.' and self.index + 1 < self.source.len and self.source[self.index + 1] != '.') {
                    self.advance();
                    while (self.index < self.source.len and isNumeric(self.source[self.index])) {
                        self.advance();
                    }

                    const lexeme = self.source[lit_start..self.index];
                    return Token{ .tag = .literal_float, .lexeme = lexeme, .line = start_line, .col = start_col };
                } else {
                    const lexeme = self.source[lit_start..self.index];
                    return Token{ .tag = .literal_int, .lexeme = lexeme, .line = start_line, .col = start_col };
                }
            },
            'A'...'Z', 'a'...'z', '_' => { //identifier, keyword or boolean literal
                const lit_start = self.index;
                while (self.index < self.source.len and isIdentifierValid(self.source[self.index])) {
                    self.advance();
                }
                const lexeme = self.source[lit_start..self.index];

                const tag = tree.tree.getKeyword(lexeme) catch {
                    //identifier fallback if lexeme is not valid keyword
                    return Token{ .tag = .identifier, .lexeme = lexeme, .line = start_line, .col = start_col };
                };

                if (std.mem.eql(u8, lexeme, "true") or std.mem.eql(u8, lexeme, "false")) {
                    return Token{ .tag = .literal_bool, .lexeme = lexeme, .line = start_line, .col = start_col };
                }

                return Token{ .tag = tag, .lexeme = lexeme, .line = start_line, .col = start_col };
            },
            else => {
                self.advance();
                return Token{ .tag = .invalid, .lexeme = self.source[start..self.index], .line = start_line, .col = start_col };
            },
        }
    }

    fn advance(self: *Lexer) void {
        if (self.index < self.source.len) {
            self.index += 1;
            self.col += 1;
        }
    }

    /// Skip whitespace and comments.
    fn skip(self: *Lexer) void {
        while (self.index < self.source.len) {
            const c = self.source[self.index];
            switch (c) {
                ' ', '\t', '\r' => {
                    self.advance();
                },
                '\n' => {
                    self.line += 1;
                    self.col = 1;
                    self.index += 1;
                },

                '#' => {
                    while (self.index < self.source.len and self.source[self.index] != '\n') {
                        self.advance();
                    }
                    if (self.index < self.source.len) {
                        self.line += 1;
                        self.col = 1;
                        self.index += 1;
                    }
                },
                '/' => {
                    if (self.source[self.index + 1] == '/') {
                        while (self.index < self.source.len and self.source[self.index] != '\n') {
                            self.advance();
                        }
                        if (self.index < self.source.len) {
                            self.line += 1;
                            self.col = 1;
                            self.index += 1;
                        }
                    }
                    break;
                },
                else => break,
            }
        }
    }
};

pub fn getErrMsg(e: Error) []const u8 {
    return switch (e) {
        Error.OutOfMemory => "Out Of Memory",
        Error.UnknownKeyword => "Unknown Keyword",
    };
}

inline fn isNumeric(char: u8) bool {
    return char >= '0' and char <= '9';
}

inline fn isIdentifierValid(char: u8) bool {
    return (char >= 'A' and char <= 'Z') or (char >= 'a' and char <= 'z') or (char >= '0' and char <= '9') or char == '_';
}
