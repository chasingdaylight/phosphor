//! `phosphor doc-pictures IMAGES WORK`: for developers. `zig build` runs
//! it to make the pictures of the documentation again.
const std = @import("std");
const sysinfo = @import("builtin");
const make = if (sysinfo.target.os.tag == .windows) @import("../gui/doc_pictures/run.zig").run else unavailable;

pub const command = "doc-pictures";
pub const usage =
    \\usage: phosphor doc-pictures IMAGES WORK
    \\  For developers; `zig build` runs it. Makes the pictures of the
    \\  documentation and the readme again in the folder IMAGES, from a
    \\  built-in scene, and writes only those that changed. WORK is a
    \\  folder for its own files.
    \\
;

pub fn run(init: std.process.Init, args: []const []const u8) !void {
    var buffer: [512]u8 = undefined;
    var writer = std.Io.File.stderr().writerStreaming(init.io, &buffer);
    const notes = &writer.interface;
    defer notes.flush() catch {};
    if (args.len != 2) {
        try notes.writeAll(usage);
        return error.BadUsage;
    }
    return make(init, notes, args[0], args[1]);
}

fn unavailable(_: std.process.Init, notes: *std.Io.Writer, _: []const u8, _: []const u8) !void {
    try notes.writeAll("The pictures need Windows for now.\n");
}
