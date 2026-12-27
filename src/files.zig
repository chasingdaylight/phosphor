//! Writes files whole or not at all: what was there stays until all of
//! the new file is on the disk.
const std = @import("std");

pub const Folders = enum {
    /// Those that are missing are made.
    make,
    /// It is an error if one is missing.
    expect,
};

pub fn save(io: std.Io, file: []const u8, bytes: []const u8, folders: Folders) !void {
    return saveFrom(io, file, Bytes{ .bytes = bytes }, folders);
}

/// `content` has `write(content, *std.Io.Writer) std.Io.Writer.Error!void`.
pub fn saveFrom(io: std.Io, file: []const u8, content: anytype, folders: Folders) !void {
    var made = try std.Io.Dir.cwd().createFileAtomic(io, file, .{ .make_path = folders == .make, .replace = true });
    defer made.deinit(io);
    var buffer: [4096]u8 = undefined;
    var writer = made.file.writerStreaming(io, &buffer);
    fill(&writer.interface, content) catch return writer.err.?;
    try made.replace(io);
}

fn fill(out: *std.Io.Writer, content: anytype) std.Io.Writer.Error!void {
    try content.write(out);
    try out.flush();
}

const Bytes = struct {
    bytes: []const u8,

    fn write(content: Bytes, out: *std.Io.Writer) std.Io.Writer.Error!void {
        try out.writeAll(content.bytes);
    }
};
