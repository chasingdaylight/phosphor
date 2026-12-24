//! Reader for the ASCII animation list (`.afa`).
const std = @import("std");
const Animation = @import("Animation.zig");

/// Parses the text of an `.afa` file: one frame name per line.
pub fn parse(gpa: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Animation {
    var animation: Animation = .init(gpa);
    errdefer animation.deinit();
    const arena = animation.arena.allocator();
    var names: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |full_line| {
        const line = std.mem.trim(u8, full_line, " \t\r");
        if (line.len == 0 or line[0] == ';') continue;
        if (std.ascii.startsWithIgnoreCase(line, "set ") or std.ascii.startsWithIgnoreCase(line, "set\t")) {
            var words = std.mem.tokenizeAny(u8, line[3..], " \t");
            const key = words.next() orelse continue;
            const value = try arena.dupe(u8, std.mem.trim(u8, words.rest(), " \t"));
            if (std.ascii.findIgnoreCase(key, "aut") != null) animation.author = value;
            if (std.ascii.findIgnoreCase(key, "site") != null) animation.site = value;
            continue;
        }
        try names.append(arena, try arena.dupe(u8, line));
    }
    animation.frames = .{ .names = try names.toOwnedSlice(arena) };
    return animation;
}
