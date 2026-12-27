//! The commands typed before, kept in a file across runs.
const std = @import("std");
const limits = @import("../constants/limits.zig");

const History = @This();

/// The lines that ask for the file to be tidied.
const tidy_at = 2 * limits.history_lines;

io: std.Io,
/// Null keeps nothing.
path: ?[]const u8 = null,

/// Adds the lines of earlier runs to `lines`, oldest first. A file that
/// cannot be read counts as empty.
pub fn load(history: History, arena: std.mem.Allocator, lines: *std.ArrayList([]const u8)) error{OutOfMemory}!void {
    const path = history.path orelse return;
    const bytes = std.Io.Dir.cwd().readFileAlloc(history.io, path, arena, .limited(limits.history_bytes)) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return,
    };
    var all: std.ArrayList([]const u8) = .empty;
    var each = std.mem.tokenizeAny(u8, bytes, "\r\n");
    while (each.next()) |line| try all.append(arena, line);
    const recent = all.items[all.items.len -| limits.history_lines..];
    try lines.appendSlice(arena, recent);
    if (all.items.len > tidy_at) history.rewrite(path, recent) catch {};
}

fn rewrite(history: History, path: []const u8, lines: []const []const u8) !void {
    var file = try std.Io.Dir.cwd().createFile(history.io, path, .{});
    defer file.close(history.io);
    var buffer: [4096]u8 = undefined;
    var writer = file.writerStreaming(history.io, &buffer);
    for (lines) |line| try writer.interface.print("{s}\n", .{line});
    try writer.interface.flush();
}

/// Writes a line at the end at once, so that nothing is lost however
/// the program ends. Failing to is no reason to stop.
pub fn add(history: History, line: []const u8) void {
    const path = history.path orelse return;
    history.append(path, line) catch {};
}

fn append(history: History, path: []const u8, line: []const u8) !void {
    const cwd = std.Io.Dir.cwd();
    if (std.Io.Dir.path.dirname(path)) |folder| try cwd.createDirPath(history.io, folder);
    var file = try cwd.createFile(history.io, path, .{ .truncate = false });
    defer file.close(history.io);
    var buffer: [1024]u8 = undefined;
    var writer = file.writer(history.io, &buffer);
    try writer.seekTo(try file.length(history.io));
    try writer.interface.print("{s}\n", .{line});
    try writer.interface.flush();
}
