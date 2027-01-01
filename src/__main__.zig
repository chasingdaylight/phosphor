const std = @import("std");
const rstd = @import("rstd");
const scan = @import("cli/scan.zig");
const still = @import("cli/still.zig");
const play = @import("cli/play.zig");
const check = @import("cli/check.zig");
const gui = @import("cli/gui.zig");
const renderer = @import("cli/renderer.zig");
const facts = @import("cli/facts.zig");
const doc_pictures = @import("cli/doc_pictures.zig");
const version = @import("build_options").version;

const usage =
    \\usage: phosphor scan DIR
    \\       phosphor --version
    \\
;

/// What the program ends with after wrong arguments, and after `check`
/// found a line that is refused or a file that cannot be read.
const wrong_usage = 2;
const refused = 1;

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var buffer: [4096]u8 = undefined;
    var writer = rstd.io.stdout().writerStreaming(init.io, &buffer);
    const out = &writer.interface;
    defer out.flush() catch {};
    run(init, out, args) catch |err| {
        const code: u8 = switch (err) {
            error.BadUsage => wrong_usage,
            error.MissingValue, error.BadNumber => named: {
                out.print("{t}\n", .{err}) catch {};
                break :named wrong_usage;
            },
            error.Refused => refused,
            else => return err,
        };
        out.flush() catch {};
        std.process.exit(code);
    };
}

fn run(init: std.process.Init, out: *std.Io.Writer, args: []const []const u8) !void {
    if (args.len == 2 and std.mem.eql(u8, args[1], "--version")) return out.print("phosphor {s}\n", .{version});
    if (gui.isWindowCommand(args[1..])) return gui.run(init, out, args[1..]);
    if (args.len == 3 and std.mem.eql(u8, args[1], "scan")) {
        return scan.run(init, out, args[2]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "still")) {
        return still.run(init.gpa, init.io, out, args[2..]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "play")) {
        return play.run(init, out, args[2..]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "check")) {
        return check.run(init, out, args[2..]);
    }
    if (args.len == 2 and std.mem.eql(u8, args[1], facts.command)) return facts.run(out);
    if (args.len >= 2 and std.mem.eql(u8, args[1], renderer.command)) {
        return renderer.run(init, out, args[2..]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], doc_pictures.command)) {
        return doc_pictures.run(init, args[2..]);
    }
    try out.writeAll(gui.usage);
    try out.writeAll(usage);
    try out.writeAll(still.usage);
    try out.writeAll(play.usage);
    try out.writeAll(check.usage);
    try out.writeAll(renderer.usage);
    try out.writeAll(facts.usage);
    try out.writeAll(doc_pictures.usage);
    if (!(args.len == 2 and std.mem.eql(u8, args[1], "--help"))) return error.BadUsage;
}
