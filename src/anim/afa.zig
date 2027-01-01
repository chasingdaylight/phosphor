//! Reader for the ASCII animation list (`.afa`).
const std = @import("std");
const Animation = @import("Animation.zig");

/// A `set` line. `key` is null if it names nothing. A line that is neither
/// the author nor the site is skipped.
pub const Setting = struct {
    key: ?[]const u8,
    value: []const u8,
    is_author: bool,
    is_site: bool,
};

/// The setting of a line without its blanks; null for another line.
pub fn settingOf(line: []const u8) ?Setting {
    if (!std.ascii.startsWithIgnoreCase(line, "set ") and !std.ascii.startsWithIgnoreCase(line, "set\t")) return null;
    var words = std.mem.tokenizeAny(u8, line[3..], " \t");
    const key = words.next() orelse return .{ .key = null, .value = "", .is_author = false, .is_site = false };
    return .{
        .key = key,
        .value = std.mem.trim(u8, words.rest(), " \t"),
        .is_author = std.ascii.findIgnoreCase(key, "aut") != null,
        .is_site = std.ascii.findIgnoreCase(key, "site") != null,
    };
}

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
        if (settingOf(line)) |setting| {
            const value = try arena.dupe(u8, setting.value);
            if (setting.is_author) animation.author = value;
            if (setting.is_site) animation.site = value;
            continue;
        }
        try names.append(arena, try arena.dupe(u8, line));
    }
    animation.frames = .{ .names = try names.toOwnedSlice(arena) };
    return animation;
}
