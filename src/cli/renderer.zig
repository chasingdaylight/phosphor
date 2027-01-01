//! `phosphor renderer`: the drawing process, for the window that started it
//! or for another program.
const std = @import("std");
const rstd = @import("rstd");
const sysinfo = @import("builtin");
const limits = @import("../constants/limits.zig");
const Server = @import("../renderer/Server.zig");
const run_renderer = if (sysinfo.target.os.tag == .windows) @import("../renderer/run.zig").run else unavailable;
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const places = @import("../site/places.zig");

pub const command = "renderer";
/// Followed by the link name of the window and the size of the dome master.
pub const link_option = "--link";

pub const usage =
    \\usage: phosphor renderer [--dsuser DIR] [--ad DIR] [--cpu]
    \\  Draws for another program, over standard input and output.
    \\
;

pub fn run(process: std.process.Init, out: *std.Io.Writer, args: []const []const u8) !void {
    if (args.len == 3 and std.mem.eql(u8, args[0], link_option)) {
        const size = std.fmt.parseInt(u32, args[2], 10) catch 0;
        if (size == 0 or size > limits.picture) {
            try out.writeAll(usage);
            return error.BadUsage;
        }
        return run_renderer(process, args[1], size);
    }
    var given = Site.empty_command_line;
    var gpu = true;
    var at: usize = 0;
    while (at < args.len) : (at += 1) {
        const field = Site.option(args[at]) orelse {
            if (!std.mem.eql(u8, args[at], "--cpu")) {
                try out.writeAll(usage);
                return error.BadUsage;
            }
            gpu = false;
            continue;
        };
        at += 1;
        if (at == args.len) {
            try out.writeAll(usage);
            return error.BadUsage;
        }
        given.set(field, args[at]);
    }
    const arena = process.arena.allocator();
    const file = try places.besideProgram(arena, process.io, Settings.file_name);
    const site: Site = try .fromFile(arena, process.io, process.environ_map, given, file);
    var server: Server = .init(process.gpa, process.io, site, gpu);
    server.sky.slots = try .loadBesideProgram(arena, process.io);
    defer server.deinit();
    var in = rstd.io.stdin().readerStreaming(process.io, try arena.alloc(u8, 1 << 16));
    return server.run(&in.interface, out);
}

fn unavailable(_: std.process.Init, _: []const u8, _: u32) !void {
    return error.WindowsOnly;
}
