const std = @import("std");
const clap = @import("clap");
const err = @import("err.zig");

// Compiler imports
const lexer = @import("compile/lexer.zig");

const clon = @import("clon/parser.zig");

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const allocator = init.arena.allocator();

    var clock = std.Io.Clock.awake;
    const start_time = clock.now(io);

    const params = comptime clap.parseParamsComptime(
        \\-h, --help                Display help and exit.
        \\-o, --output <FILE>       Specify output binary path.
        \\-t, --target <str>        Specify target os and instruction set. Defaults to 'native'.
        \\-r, --release <str>       Specify target release mode. Defaults to 'debug'.
        \\    --list-targets        Lists all available compilation targets.
        \\    --list-release        Lists available release modes. (optimization targets)
        \\    --print-ast           Dump the abstract syntax tree to stdout.
        \\    --direct              Point directly to a .claw file.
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
        std.debug.print("", .{});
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

    var sources = std.ArrayList([]const u8).empty;
    defer sources.deinit(allocator);

    //start compiler process here.
    if (res.args.direct != 0) {
        try sources.append(allocator, srcPath);
    } else {
        const len = try file.length(io);
        const buf = try allocator.alloc(u8, len);
        defer allocator.free(buf);

        _ = try file.readPositionalAll(init.io, buf, 0);

        var b = try clon.parse(buf, allocator);
        if (b.find("sources")) |sourceList| {
            switch (sourceList.value) {
                .array => |arr| {
                    for (arr.items) |s| {
                        switch (s) {
                            .string => |source| {
                                const slashIndex = blk: {
                                    const back = std.mem.lastIndexOf(u8, srcPath, "\\");
                                    const forward = std.mem.lastIndexOf(u8, srcPath, "/");

                                    if(back == null) {
                                        if(forward == null) {
                                            break :blk 0;
                                        } else {
                                            break :blk forward.?;
                                        }
                                    } else {
                                        break :blk @max(back.?, forward.?);
                                    }
                                };
                                const source_resolved = std.mem.concat(init.arena.allocator(), u8, &.{
                                    srcPath[0..slashIndex + 1], source
                                }) catch {
                                    err.throw(.{ .msg = "Out Of Memory Error" });
                                    return 1;
                                };
                                var paths = parsePaths(init, source_resolved);
                                defer paths.deinit(init.arena.allocator());

                                for (paths.items) |p| {
                                    try sources.append(allocator, allocator.dupe(u8, p) catch {
                                        err.throw(.{ .msg = "Out Of Memory Error" });
                                        return 1;
                                    });
                                }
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
    const e = compile(init, &sources);
    if (e != 0) return e;

    const elapsed_ns: u96 = @intCast(start_time.untilNow(io, clock).nanoseconds);
    const total_ms = @divFloor(elapsed_ns, std.time.ns_per_ms);
    const secs = @divFloor(total_ms, std.time.ms_per_s);
    const ms = @mod(total_ms, std.time.ms_per_s);

    std.debug.print("\nCompilation complete in {}.{:0>3}s\n", .{ secs, ms });
    return 0;
}

pub fn compile(init: std.process.Init, sources: *std.ArrayList([]const u8)) u8 {
    const allocator = init.arena.allocator();
    const io = init.io;

    for (sources.items) |path| {
        std.debug.print("\n\nTOKENIZING FILE: {s}\n\n", .{path});

        var file = std.Io.Dir.cwd().openFile(io, path, .{}) catch |e| switch (e) {
            std.Io.File.OpenError.FileNotFound => {
                err.throw(.{ .msg = "Provided target file does not exist." });
                return 1;
            },
            else => return 1,
        };
        defer file.close(io);

        const len = file.length(io) catch {
            err.throw(.{ .msg = "Length Error" });
            return 1;
        };
        // use gpa since we dont want to hold the buffer in ram
        // for all of runtime
        const buf = init.gpa.alloc(u8, len) catch {
            err.throw(.{ .msg = "Out Of Memory Error" });
            return 1;
        };
        defer init.gpa.free(buf);

        _ = file.readPositionalAll(io, buf, 0) catch err.throw(.{ .msg = "Read Positional Error" });

        var lex = lexer.Lexer.init(buf, allocator);
        var cur = lex.next() catch |e| {
            err.throw(.{ .msg = lexer.getErrMsg(e) });
            return 1;
        };

        while (cur.tag != .eof) {
            const tag = cur.tag;
            switch (tag) {
                .identifier => std.debug.print("{s}", .{cur.lexeme}),
                .literal_string => std.debug.print("{s}", .{cur.lexeme}),
                .literal_char => std.debug.print("{s}", .{cur.lexeme}),
                .literal_int => std.debug.print("{s}", .{cur.lexeme}),
                .literal_bool => std.debug.print("{s}", .{cur.lexeme}),
                else => std.debug.print("{s}", .{tag.getLabel()}),
            }
            std.debug.print(" ", .{});

            cur = lex.next() catch |e| {
                err.throw(.{ .msg = lexer.getErrMsg(e) });
                return 1;
            };
        }

        std.debug.print("\n", .{});
    }
    return 0;
}

pub fn parsePaths(init: std.process.Init, path: []u8) std.ArrayList([]const u8) {
    const allocator = init.arena.allocator();
    const io = init.io;

    if (path.len == 0) {
        err.throw(.{ .msg = "Provided target file is empty string" });
    }

    var arr: std.ArrayList([]const u8) = .empty;

    if (path[path.len - 1] == '*') { //glob
        if (path.len > 1 and path[path.len - 2] == '*') { //recursive glob
            const dir = std.Io.Dir.cwd().openDir(io, path[0..(path.len - 2)], .{ .iterate = true }) catch |e| switch (e) {
                std.Io.Dir.OpenError.FileNotFound => {
                    err.throw(.{ .msg = "Provided target file does not exist." });
                    return arr;
                },
                else => return arr,
            };
            defer dir.close(io);

            var walker = dir.walk(allocator) catch {
                err.throw(.{ .msg = "Out of Memory" });
                return arr;
            };
            defer walker.deinit();

            while (walker.next(io) catch {
                err.throw(.{ .msg = "Walker Error" });
                return arr;
            }) |entry| {
                const name = std.mem.concat(allocator, u8, &.{path[0..(path.len - 2)], entry.path }) catch {
                    err.throw(.{ .msg = "Out of Memory" });
                    return arr;
                };

                if (entry.kind == .file and std.mem.endsWith(u8, name, ".claw")) {
                    arr.append(allocator, name) catch {
                        err.throw(.{ .msg = "Out of Memory" });
                    };
                }
            }
        } else { //non-recursive
            const dir = std.Io.Dir.cwd().openDir(io, path[0..(path.len - 1)], .{ .iterate = true }) catch |e| switch (e) {
                std.Io.Dir.OpenError.FileNotFound => {
                    err.throw(.{ .msg = "Provided target file does not exist." });
                    return arr;
                },
                else => return arr,
            };
            defer dir.close(io);
            var iterator = dir.iterateAssumeFirstIteration();

            while (iterator.next(io) catch {
                err.throw(.{ .msg = "Iterator Error" });
                return arr;
            }) |entry| {
                const name = std.mem.concat(allocator, u8, &.{ path[0..(path.len - 1)], entry.name }) catch {
                    err.throw(.{ .msg = "Out of Memory" });
                    return arr;
                };

                if (entry.kind == .file and std.mem.endsWith(u8, name, ".claw")) {
                    arr.append(allocator, name) catch {
                        err.throw(.{ .msg = "Out of Memory" });
                    };
                }
            }
        }
    } else { //single file
        arr.append(allocator, path) catch {
            err.throw(.{ .msg = "Out of Memory" });
        };
    }

    return arr;
}
