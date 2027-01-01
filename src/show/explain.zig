//! Explains in words why a line of a show is refused. The words of the show
//! and the keywords are in backticks, as Markdown marks code.
const std = @import("std");
const Fault = @import("parse.zig").Fault;

/// Longer lists of keywords help nobody.
const max_listed = 14;

pub fn fault(arena: std.mem.Allocator, it: Fault) error{OutOfMemory}![]const u8 {
    const word = it.word orelse "";
    return switch (it.err) {
        error.UnknownWord => if (it.expected.len > max_listed)
            arena.print("`{s}` is not a command", .{word})
        else
            arena.print("`{s}` does not fit here; it can be {s}", .{ word, try list(arena, it.expected, "") }),
        error.AmbiguousWord => arena.print("`{s}` is too short; it could be {s}", .{ word, try list(arena, it.expected, word) }),
        error.MissingWord => if (it.expected.len > 0 and it.expected.len <= max_listed)
            arena.print("the end is missing; it can go on with {s}", .{try list(arena, it.expected, "")})
        else
            "the end is missing",
        error.BadValue => arena.print("`{s}` cannot be read as a value", .{word}),
    };
}

/// The names that begin with `start`, as `a or b` or `a, b, or c`.
fn list(arena: std.mem.Allocator, names: []const []const u8, start: []const u8) error{OutOfMemory}![]const u8 {
    var fitting: std.ArrayList([]const u8) = .empty;
    for (names) |name| if (std.ascii.startsWithIgnoreCase(name, start)) try fitting.append(arena, try arena.print("`{s}`", .{name}));
    const all = fitting.items;
    if (all.len < 2) return if (all.len == 1) all[0] else "";
    return arena.print("{s}{s} or {s}", .{ try std.mem.join(arena, ", ", all[0 .. all.len - 1]), if (all.len > 2) "," else "", all[all.len - 1] });
}
