//! Where the programs keep their files.
const std = @import("std");

const path = std.Io.Dir.path;

/// The time zones that were downloaded, for `state`.
pub const time_zones = "tzdata.zi";

/// For what a program remembers by itself. Null if the system does not
/// say.
pub fn state(arena: std.mem.Allocator, environ: *const std.process.Environ.Map, name: []const u8) error{OutOfMemory}!?[]const u8 {
    for ([_][]const u8{ "LOCALAPPDATA", "XDG_STATE_HOME" }) |variable| {
        if (environ.get(variable)) |folder| return try path.join(arena, &.{ folder, "phosphor", name });
    }
    const home = environ.get("HOME") orelse return null;
    return try path.join(arena, &.{ home, ".local/state/phosphor", name });
}

/// Next to the program itself. Null if the system does not say where
/// that is.
pub fn besideProgram(arena: std.mem.Allocator, io: std.Io, name: []const u8) error{OutOfMemory}!?[]const u8 {
    const folder = std.process.executableDirPathAlloc(io, arena) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    };
    return try path.join(arena, &.{ folder, name });
}
