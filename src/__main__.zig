const std = @import("std");
const scan = @import("cli/scan.zig");
const render = @import("cli/render.zig");
const play = @import("cli/play.zig");
const check = @import("cli/check.zig");
const gui = @import("cli/gui.zig");
const renderer = @import("cli/renderer.zig");
const version = @import("build_options").version;

const usage =
    \\usage: phosphor scan DIR
    \\       phosphor --version
    \\
;

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var buffer: [4096]u8 = undefined;
    var writer = std.Io.File.stdout().writerStreaming(init.io, &buffer);
    const out = &writer.interface;
    defer out.flush() catch {};
    if (args.len == 2 and std.mem.eql(u8, args[1], "--version")) return out.print("phosphor {s}\n", .{version});
    if (gui.wanted(args[1..])) return gui.run(init, out, args[1..]);
    if (args.len == 3 and std.mem.eql(u8, args[1], "scan")) {
        return scan.run(init, out, args[2]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "render")) {
        return render.run(init.gpa, init.io, out, args[2..]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "play")) {
        return play.run(init, out, args[2..]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "check")) {
        return check.run(init, out, args[2..]);
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], renderer.command)) {
        return renderer.run(init, out, args[2..]);
    }
    try out.writeAll(gui.usage);
    try out.writeAll(usage);
    try out.writeAll(render.usage);
    try out.writeAll(play.usage);
    try out.writeAll(check.usage);
    try out.writeAll(renderer.usage);
}
