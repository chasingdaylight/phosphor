//! `phosphor doc-pictures IMAGES WORK`: for developers. `zig build` runs
//! it to make the pictures of the documentation again.
const std = @import("std");
const rstd = @import("rstd");
const sysinfo = @import("builtin");
const run_doc_pictures = if (sysinfo.target.os.tag == .windows) @import("../gui/doc_pictures/run.zig").run else unavailable;

pub const command = "doc-pictures";
pub const usage =
    \\usage: phosphor doc-pictures IMAGES WORK
    \\  For developers; `zig build` runs it. Makes the pictures of the
    \\  documentation and the readme from a built-in scene, and writes them
    \\  to the folder WORK, with its own files. In the folder IMAGES, it
    \\  writes only those that changed.
    \\
;

pub fn run(init: std.process.Init, args: []const []const u8) !void {
    var buffer: [512]u8 = undefined;
    var writer = rstd.io.stderr().writerStreaming(init.io, &buffer);
    const stderr = &writer.interface;
    defer stderr.flush() catch {};
    if (args.len != 2) {
        try stderr.writeAll(usage);
        return error.BadUsage;
    }
    return run_doc_pictures(init, stderr, args[0], args[1]);
}

fn unavailable(_: std.process.Init, stderr: *std.Io.Writer, _: []const u8, _: []const u8) !void {
    try stderr.writeAll("The pictures need Windows for now.\n");
}
