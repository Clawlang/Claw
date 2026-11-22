const std = @import("std");
const clap = @import("clap");
const err = @import("err.zig");

// Compiler imports
const lexer = @import("compile/lexer.zig");

const clon = @import("clon/parser.zig");

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const allocator = init.arena.allocator();

    const params = comptime clap.parseParamsComptime(
        \\-h, --help                Display help and exit.
        \\-o, --output <FILE>       Specify output binary path.
        \\-t, --target <str>        Specify target os and instruction set. Defaults to 'native'.
        \\-r, --release <str>       Specify target release mode. Defaults to 'Debug'.
        \\    --list-targets        Lists all available compilation targets.
        \\    --list-release        Lists available release modes. (optimization targets)
        \\    --print-ast           Dump the abstract syntax tree to stdout.
        \\    --direct              Point directly to a .claw file.
        \\    --clawc               Enable the c compiler and link libc. 
        \\    --clawcpp             Enable the c++ compiler and link libcpp.
        \\<FILE>                    The input .clon project file.
    );

    const parser = .{
        .FILE = clap.parsers.string,
        .string = clap.parsers.string,
        .str = clap.parsers.string,
        .u8 = clap.parsers.int(u8, 0),
        .u16 = clap.parsers.int(u16, 0),
        .u32 = clap.parsers.int(u32, 0),
        .u64 = clap.parsers.int(u64, 0),
        .usize = clap.parsers.int(usize, 0),
        .i8 = clap.parsers.int(i8, 0),
        .i16 = clap.parsers.int(i16, 0),
        .i32 = clap.parsers.int(i32, 0),
        .i64 = clap.parsers.int(i64, 0),
        .isize = clap.parsers.int(isize, 0),
        .f32 = clap.parsers.float(f32),
        .f64 = clap.parsers.float(f64),
    };

    var diag = clap.Diagnostic{};
    var res = clap.parse(clap.Help, &params, parser, init.minimal.args, .{
        .diagnostic = &diag,
        .allocator = init.gpa,
    }) catch |e| {
        try diag.reportToFile(io, .stderr(), e);
        return 1;
    };
    defer res.deinit();

    // Handle arguments
    if (res.args.help != 0) {
        std.debug.print("Usage: claw [options] <FILE>\n\nOptions:\n", .{});
        var buffered_writer = std.Io.File.stdout().writerStreaming(io, &struct {
            var buf: [4096]u8 = undefined;
        }.buf);
        const stdout = &buffered_writer.interface;

        try clap.help(stdout, clap.Help, &params, .{});
        try buffered_writer.flush();
        return 0;
    }

    if (@field(res.args, "list-targets") != 0) {
        return 0;
    }

    if (@field(res.args, "list-release") != 0) {
        return 0;
    }

    const srcPath = res.positionals[0] orelse {
        err.throw(.{ .msg = "No target file provided." });
        return 1;
    };

    var file = std.Io.Dir.cwd().openFile(io, srcPath, .{}) catch |e| switch (e) {
        std.Io.File.OpenError.FileNotFound => {
            err.throw(.{ .msg = "Provided target file does not exist." });
            return 1;
        },
        else => return e,
    };
    defer file.close(io);

    //start compiler process here.
    if (res.args.direct != 0) {
        var sources = std.ArrayList([]const u8).empty;

        try sources.append(allocator, srcPath);
        try compile(init, &sources);
    } else {
        const len = try file.length(io);
        const buf = try allocator.alloc(u8, len);
        defer allocator.free(buf);

        _ = try file.readPositionalAll(init.io, buf, 0);

        const b = try clon.parse(buf, allocator);
        if (b.find("sources")) |sources| {
            switch (sources.value) {
                .array => |arr| {
                    for (arr.items) |s| {
                        switch (s) {
                            .string => {
                                //unimplemented
                            },
                            else => err.throw(.{
                                .msg = "Invalid Project Clon",
                                .detail = "'sources' field contains non-string element.",
                            }),
                        }
                    }
                },
                else => err.throw(.{
                    .msg = "Invalid Project Clon",
                    .detail = "'sources' field is not an array.",
                }),
            }
        } else {
            err.throw(.{
                .msg = "Invalid Project Clon",
                .detail = "Project clon must contain 'sources' field.",
            });
        }
    }

    std.debug.print("Compilation Complete!\n", .{});
    return 0;
}

pub fn compile(init: std.process.Init, sources: *std.ArrayList([]const u8)) !void {
    for (sources.items) |path| {
        const allocator = init.arena.allocator();
        var file = try std.Io.Dir.cwd().openFile(init.io, path, .{});
        defer file.close(init.io);

        const len = try file.length(init.io);
        // use gpa since we dont want to hold the buffer in ram
        // for all of runtime
        const buf = try init.gpa.alloc(u8, len);
        defer init.gpa.free(buf);

        _ = try file.readPositionalAll(init.io, buf, 0);
        _ = allocator;
    }
}
