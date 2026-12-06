const std = @import("std");
const lex = @import("lexer.zig");
const err = @import("../err.zig");

pub const ClonObject = struct {
    items: std.ArrayList(ClonField),

    pub fn get(self: *ClonObject, index: usize) ClonField {
        return self.items.items[index];
    }

    pub fn find(self: *ClonObject, key: []const u8) ?ClonField {
        for (self.items.items) |item| {
            if (std.mem.eql(u8, item.key, key)) return item;
        }

        return null;
    }

    pub fn contains(self: *ClonObject, key: []const u8) bool {
        for (self.items.items) |item| {
            if (std.mem.eql(u8, item.key, key)) return true;
        }

        return false;
    }
};

pub const ClonArray = std.ArrayList(ClonValue);

pub const Error = error{
    //parser errors
    UnexpectedToken,

    //other
    FloatParsingError,
    IntParsingError,
    OutOfMemory,
};

pub const ClonValue = union(enum) {
    string: []u8,
    integer: i32,
    float: f32,
    bool: bool,
    object: ClonObject,
    array: ClonArray,
};

pub const ClonField = struct {
    key: []const u8,
    value: ClonValue,
};

pub const Parser = struct {
    lexer: lex.Lexer,
    current: lex.Token,
    peek: lex.Token,
    allocator: std.mem.Allocator,

    pub fn init(clon: []u8, allocator: std.mem.Allocator) Error!Parser {
        var lexer = lex.Lexer.init(clon);
        const first = try lexer.next();
        const second = try lexer.next();

        return Parser{
            .lexer = lexer,
            .current = first,
            .peek = second,
            .allocator = allocator,
        };
    }

    fn advance(self: *Parser) void {
        self.current = self.peek;
        self.peek = self.lexer.next() catch |e| {
            self.throw(e, "");
            return;
        };
    }

    /// Expect a token, if expectation is not met, terminates
    /// and outputs an error message to the terminal.
    fn expect(self: *Parser, tag: lex.Token.Tag) Error!void {
        if (self.current.tag != tag) {
            self.throw(Error.UnexpectedToken, self.allocator.print("Expected Token: '{s}', Found '{s}' Instead.", .{ getTokenLabel(tag), getTokenLabel(self.current.tag) }) catch {
                self.throw(Error.OutOfMemory, "");
                return Error.OutOfMemory;
            });
            return Error.UnexpectedToken;
        }
        self.advance();
    }

    /// Expect a token, if expectation is not met, terminates
    /// and outputs an error message to the terminal.
    ///
    /// Returns the lexeme of the current tag
    fn getExpect(self: *Parser, tag: lex.Token.Tag) Error![]const u8 {
        const lexeme = self.current.lexeme;
        try self.expect(tag);

        return lexeme;
    }

    fn parseObject(self: *Parser) Error!ClonObject {
        try self.expect(.brace_l);
        var obj = ClonObject{ .items = .empty };
        errdefer obj.items.deinit(self.allocator);

        while (self.current.tag != .brace_r and self.current.tag != .eof) {
            try self.expect(.dot); //expect leading dot on fields
            const identity = try self.getExpect(.identifier);

            try self.expect(.equals);

            const val = try self.parseValue();
            try obj.items.append(self.allocator, ClonField{ .key = identity, .value = val });

            if (self.current.tag != .comma) {
                break;
            } else {
                try self.expect(.comma);
            }
        }

        try self.expect(.brace_r);
        return obj;
    }

    fn parseArray(self: *Parser) Error!ClonArray {
        try self.expect(.bracket_l);
        var arr = ClonArray.empty;
        errdefer arr.deinit(self.allocator);

        while (self.current.tag != .bracket_r and self.current.tag != .eof) {
            const val = try self.parseValue();
            try arr.append(self.allocator, val);

            if (self.current.tag != .comma) {
                break;
            } else {
                try self.expect(.comma);
            }
        }

        try self.expect(.bracket_r);
        return arr;
    }

    fn parseValue(self: *Parser) Error!ClonValue {
        switch (self.current.tag) {
            .literal_string => { //string
                const lexeme = self.current.lexeme;

                if (lexeme[lexeme.len - 1] != '"') self.throw(Error.UnexpectedToken, "String Literal Does Not End.");

                self.advance();
                return ClonValue{ .string = lexeme[1 .. lexeme.len - 1] };
            },
            .literal_int => { //number
                const start = self.current.lexeme;
                self.advance();
                if (self.current.tag == .dot) { //float
                    self.advance();
                    const end = try self.getExpect(.literal_int);

                    const strlist = [_][]const u8{ start, ".", end };
                    const floatstr = std.mem.concat(self.allocator, u8, &strlist) catch {
                        self.throw(Error.OutOfMemory, "");
                        return Error.OutOfMemory;
                    };
                    defer self.allocator.free(floatstr);

                    return ClonValue{ .float = std.fmt.parseFloat(f32, floatstr) catch {
                        self.throw(Error.FloatParsingError, floatstr);
                        return Error.FloatParsingError;
                    } };
                } else { //int
                    return ClonValue{ .integer = std.fmt.parseInt(i32, start, 0) catch {
                        self.throw(Error.IntParsingError, start);
                        return Error.IntParsingError;
                    } };
                }
            },
            .brace_l => { //object
                return ClonValue{ .object = try self.parseObject() };
            },
            .bracket_l => { //object
                return ClonValue{ .array = try self.parseArray() };
            },
            .identifier => { //bool (hopefully)
                const lexeme = self.current.lexeme;
                defer self.advance();

                if (std.mem.eql(u8, lexeme, "true")) {
                    return ClonValue{ .bool = true };
                } else if (std.mem.eql(u8, lexeme, "false")) {
                    return ClonValue{ .bool = false };
                } else {
                    self.throw(Error.UnexpectedToken, self.allocator.print("Expected: 'Assignment', Found: '{s}' Instead.", .{getTokenLabel(self.current.tag)}) catch {
                        self.throw(Error.OutOfMemory, "");
                        return Error.UnexpectedToken;
                    });
                    return Error.UnexpectedToken;
                }
            },
            else => {
                self.throw(Error.UnexpectedToken, self.allocator.print("Expected: 'Assignment', Found '{s}' Instead.", .{getTokenLabel(self.current.tag)}) catch {
                    self.throw(Error.OutOfMemory, "");
                    return Error.OutOfMemory;
                });
                return Error.UnexpectedToken;
            },
        }
    }

    /// Throws the given error and terminates the program.
    pub fn throw(self: *Parser, e: Error, detail: []const u8) void {
        err.throw(.{
            .msg = getErrMsg(e),
            .detail = detail,
            .source = self.lexer.source,
            .loc = self.current.lexeme.ptr - self.lexer.source.ptr,
            .line = self.current.line,
            .lexeme = self.current.lexeme,
        });
    }
};

pub fn parse(clon: []u8, allocator: std.mem.Allocator) !ClonObject {
    var parser = try Parser.init(clon, allocator);
    return try parser.parseObject();
}

pub fn getTokenLabel(tag: lex.Token.Tag) []const u8 {
    return switch (tag) {
        .identifier => "Identifier",
        .brace_l => "{",
        .brace_r => "}",
        .bracket_l => "[",
        .bracket_r => "]",
        .dot => ".",
        .comma => ",",
        .equals => "=",
        .literal_int => "Numeric Literal",
        .literal_string => "String Literal",
        .eof => "EOF",
    };
}

pub fn getErrMsg(e: Error) []const u8 {
    return switch (e) {
        Error.UnexpectedToken => "Unexpected Token",

        Error.IntParsingError => "Error Parsing Integer Literal",
        Error.FloatParsingError => "Error Parsing Float Literal",

        Error.OutOfMemory => "Out Of Memory",
    };
}

pub fn print(clon: ClonValue) void {
    switch (clon) {
        .string => std.debug.print("{s}\n", .{clon.string}),
        .integer => std.debug.print("{d}\n", .{clon.integer}),
        .float => std.debug.print("{d}\n", .{clon.float}),
        .bool => std.debug.print("{}\n", .{clon.bool}),
        .array => |a| {
            std.debug.print("[\n", .{});
            for (a.items) |i| {
                const t = switch (i) {
                    .string => "string",
                    .integer => "int",
                    .float => "float",
                    .bool => "bool",
                    .array => "array",
                    .object => "object",
                };

                std.debug.print("   ({s}) ", .{t}); //indentation
                print(i);
            }
            std.debug.print("]\n", .{});
        },
        .object => |o| {
            std.debug.print("{{\n", .{});
            for (o.items) |i| {
                const t = switch (i.value) {
                    .string => "string",
                    .integer => "int",
                    .float => "float",
                    .bool => "bool",
                    .array => "array",
                    .object => "object",
                };
                std.debug.print("   {s}: {s} = ", .{ i.key, t });
                print(i.value);
            }
            std.debug.print("}}\n", .{});
        },
    }
}
