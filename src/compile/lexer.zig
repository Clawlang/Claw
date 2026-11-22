const std = @import("std");

const tree = @import("lexertree.zig");
const err = @import("../err.zig");

pub const Error = error{
    UnknownKeyword,
    OutOfMemory,
    UnexpectedToken,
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
        literal_integer,
        literal_float,
        literal_char,
        literal_string,

        //keywords
        kw_fn,
        kw_type,
        kw_enum,
        kw_struct,
        kw_alias,
        kw_opaque,
        kw_var,
        kw_const,
        kw_event,
        kw_do,
        kw_on,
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
        less, // <
        greater, // >
        less_or_equal, // <=
        greater_or_equal, // >=
        equals, // ==
        not_equals, // !=
        reference, // & (can also mean bitwise and)
        optional, // ?
        range, // ..
        arrow, // =>
        plus_assign, // +=
        minus_assign, // -=
        multiply_assign, // *=
        divide_assign, // /=
        bitwise_xor, // ^
        bitwise_not, // ~
        shift_left, // <<
        shift_right, // >>

        pub fn getLabel(self: Tag) []const u8 {
            return switch (self) {
                .eof => "End Of File",
                .identifier => "Identifier",
                .literal_integer => "Number Literal",
                .literal_char => "Char Literal",
                .literal_string => "String Literal",
                .kw_fn => "fn",
                .kw_type => "type",
                .kw_enum => "enum",
                .kw_struct => "struct",
                .kw_alias => "alias",
                .kw_opaque => "opaque",
                .kw_var => "var",
                .kw_const => "const",
                .kw_event => "event",
                .kw_do => "do",
                .kw_on => "on",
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
                .less => "<",
                .greater => ">",
                .less_or_equal => "-=",
                .greater_or_equal => ">=",
                .equals => "==",
                .not_equals => "!=",
                .reference => "&",
                .optional => "?",
                .range => "..",
                .arrow => "->",
                .plus_assign => "+=",
                .minus_assign => "-=",
                .multiply_assign => "*=",
                .divide_assign => "/=",
                .bitwise_xor => "^",
                .bitwise_not => "~",
                .shift_left => "<<",
                .shift_right => ">>",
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
    }

    fn advance(self: *Lexer) void {
        self.index += 1;
        self.col += 1;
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
                    while (self.source[self.index] != '\n') {
                        self.advance();
                    }
                    self.line += 1;
                    self.col = 1;
                    self.index += 1;
                },
                '/' => {
                    if (self.source[self.index + 1] == '/') {
                        while (self.source[self.index] != '\n') {
                            self.advance();
                        }
                        self.line += 1;
                        self.col = 1;
                        self.index += 1;
                    }
                },
                else => break,
            }
        }
    }

    /// Expect a token, if expectation is not met, terminates
    /// and outputs an error message to the terminal.
    fn expect(self: *Lexer, tag: Token.Tag) Error!void {
        const token = self.next() catch |e| {
            err.throw(.{
                .msg = getErrMsg(e),
                .source = self.source,
                .line = self.line,
                .loc = self.index,
                .col = self.col,
            });
            return e;
        };

        if (token.tag != tag) {
            err.throw(.{
                .msg = getErrMsg(Error.UnexpectedToken),
                .detail = self.allocator.print("Expected Token: '{s}', Found '{s}' Instead.", .{ tag.getLabel(), token.tag.getLabel() }),
                .source = self.source,
                .lexeme = token.lexeme,
                .line = self.line,
                .loc = self.index,
            }) catch {
                err.throw(.{
                    .msg = getErrMsg(Error.OutOfMemory),
                });
                return Error.OutOfMemory;
            };
            return Error.UnexpectedToken;
        }
        self.advance();
    }
};

pub fn getErrMsg(e: Error) []const u8 {
    return switch (e) {
        Error.UnexpectedToken => "Unexpected Token",
        Error.OutOfMemory => "Out Of Memory",
        Error.UnexpectedToken => "Unexpected Token",
    };
}
