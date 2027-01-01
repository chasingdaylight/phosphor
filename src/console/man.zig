//! What `man` and `help` print: a section of the language reference, or the
//! list of all sections.
const std = @import("std");
const explain = @import("../show/explain.zig");
const keywords = @import("../show/keywords.zig");
const reference = @import("reference.zig");

pub const Lookup = struct {
    /// False if there is no such section.
    found: bool = true,
    lines: []const []const u8,
};

/// How the list names each kind.
const groups = [_]struct { reference.Kind, []const u8 }{
    .{ .command, "Commands of the show language:" },
    .{ .typed, "Commands of this window alone:" },
    .{ .topic, "Topics:" },
};

/// Where the summaries begin in the list.
const summary_column = 16;

const footer = "Type man NAME for all about a command or topic, as man goto. The name may be shortened as commands are. Help, Language reference has everything in one window.";

/// The lines for `name`, which may be empty for the list.
pub fn lookup(arena: std.mem.Allocator, name: []const u8) error{OutOfMemory}!Lookup {
    const all = try reference.sections(arena);
    if (name.len == 0) return .{ .lines = try list(arena, all) };
    const section = reference.find(all, name) catch |err| return .{ .found = false, .lines = try arena.dupe([]const u8, &.{switch (err) {
        error.AmbiguousWord => try explain.fault(arena, .{ .err = err, .word = name, .expected = keywords.namesOf(keywords.Verb) }),
        error.UnknownWord => try arena.print("there is no command or topic {s}; man alone lists them", .{name}),
    }}) };
    var lines: std.ArrayList([]const u8) = .empty;
    try lines.append(arena, section.title);
    var rest = std.mem.splitScalar(u8, section.body, '\r');
    while (rest.next()) |line| try lines.append(arena, line);
    return .{ .lines = lines.items };
}

fn list(arena: std.mem.Allocator, all: []const reference.Section) error{OutOfMemory}![]const []const u8 {
    var lines: std.ArrayList([]const u8) = .empty;
    for (groups) |group| {
        try lines.append(arena, group[1]);
        for (all) |section| {
            if (section.kind() != group[0]) continue;
            var line: std.ArrayList(u8) = .empty;
            try line.print(arena, "  {s} ", .{section.title});
            if (line.items.len < summary_column) try line.appendNTimes(arena, ' ', summary_column - line.items.len);
            try line.appendSlice(arena, section.summary());
            try lines.append(arena, line.items);
        }
    }
    try lines.append(arena, footer);
    return lines.items;
}
