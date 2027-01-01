//! Earlier commands, kept in a file across runs.
const std = @import("std");
const files = @import("../files.zig");
const limits = @import("../constants/limits.zig");

const History = @This();

/// With more lines than this, the file is tidied.
const rewrite_threshold = 2 * limits.history_lines;

io: std.Io,
/// Null keeps nothing.
path: ?[]const u8 = null,

pub const LoadError = std.Io.Dir.ReadFileAllocError || files.SaveError;
pub const AddError = std.Io.Dir.CreateDirPathError || std.Io.File.OpenError || std.Io.File.LengthError || std.Io.File.Writer.SeekError || std.Io.File.Writer.Error;

/// Adds the lines of earlier runs to `lines`, oldest first. There is none
/// before the first command.
pub fn load(history: History, arena: std.mem.Allocator, lines: *std.ArrayList([]const u8)) LoadError!void {
    const path = history.path orelse return;
    const bytes = std.Io.Dir.cwd().readFileAlloc(history.io, path, arena, .limited(limits.history_bytes)) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    var all: std.ArrayList([]const u8) = .empty;
    var each = std.mem.tokenizeAny(u8, bytes, "\r\n");
    while (each.next()) |line| try all.append(arena, line);
    const recent = all.items[all.items.len -| limits.history_lines..];
    try lines.appendSlice(arena, recent);
    if (all.items.len > rewrite_threshold) try files.saveFrom(history.io, path, Lines{ .lines = recent }, .expect);
}

const Lines = struct {
    lines: []const []const u8,

    pub fn write(content: Lines, out: *std.Io.Writer) std.Io.Writer.Error!void {
        for (content.lines) |line| try out.print("{s}\n", .{line});
    }
};

/// Appends a line to the file at once, so that nothing is lost however the
/// program ends.
pub fn add(history: History, line: []const u8) AddError!void {
    const path = history.path orelse return;
    const cwd = std.Io.Dir.cwd();
    if (std.Io.Dir.path.dirname(path)) |folder| try cwd.createDirPath(history.io, folder);
    var file = try cwd.createFile(history.io, path, .{ .truncate = false });
    defer file.close(history.io);
    var buffer: [1024]u8 = undefined;
    var writer = file.writer(history.io, &buffer);
    writer.seekTo(try file.length(history.io)) catch |err| switch (err) {
        error.WriteFailed => return writer.err.?,
        else => |other| return other,
    };
    writer.interface.print("{s}\n", .{line}) catch return writer.err.?;
    writer.interface.flush() catch return writer.err.?;
}
