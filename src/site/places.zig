//! Where this system's programs keep their files.
const std = @import("std");

/// `state` is what a program remembers by itself, `config` what it is
/// told.
pub const Kind = enum { state, config };

/// Null if the system does not say.
pub fn file(arena: std.mem.Allocator, environ: *const std.process.Environ.Map, kind: Kind, name: []const u8) error{OutOfMemory}!?[]const u8 {
    const join = std.Io.Dir.path.join;
    if (environ.get("LOCALAPPDATA")) |folder| return try join(arena, &.{ folder, "phosphor", name });
    const chosen, const usual = switch (kind) {
        .state => .{ "XDG_STATE_HOME", ".local/state" },
        .config => .{ "XDG_CONFIG_HOME", ".config" },
    };
    if (environ.get(chosen)) |folder| return try join(arena, &.{ folder, "phosphor", name });
    const home = environ.get("HOME") orelse return null;
    return try join(arena, &.{ home, usual, "phosphor", name });
}
