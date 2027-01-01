//! Writes files whole or not at all: the old file stays until all of the new
//! one is on the disk.
const std = @import("std");

pub const Folders = enum {
    /// Creates missing folders.
    make,
    /// A missing folder is an error.
    expect,
};

pub const SaveError = std.Io.Dir.CreateFileAtomicError || std.Io.File.Writer.Error || std.Io.File.Atomic.ReplaceError;

pub fn save(io: std.Io, file: []const u8, bytes: []const u8, folders: Folders) SaveError!void {
    return saveFrom(io, file, Bytes{ .bytes = bytes }, folders);
}

/// `content` has `write(content, *std.Io.Writer) std.Io.Writer.Error!void`.
pub fn saveFrom(io: std.Io, file: []const u8, content: anytype, folders: Folders) SaveError!void {
    var atomic_file = try std.Io.Dir.cwd().createFileAtomic(io, file, .{ .make_path = folders == .make, .replace = true });
    defer atomic_file.deinit(io);
    var buffer: [4096]u8 = undefined;
    var writer = atomic_file.file.writerStreaming(io, &buffer);
    fill(&writer.interface, content) catch return writer.err.?;
    try atomic_file.replace(io);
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
