//! The output of `ls`: the names in a folder, in columns.
const std = @import("std");
const catalog = @import("../objects/catalog.zig");
const Library = @import("../show/Library.zig");

/// Characters across.
const width = 72;

/// The lines that list the folder `name`, or the folder of `where` if there
/// is no name. Null if there is no such folder.
pub fn of(arena: std.mem.Allocator, library: *Library, name: []const u8, where: Library.Where) error{OutOfMemory}!?[]const []const u8 {
    if (library.onlyBuiltIn() and std.ascii.eqlIgnoreCase(std.mem.trimEnd(u8, name, "/"), "ad:")) {
        const names = try arena.dupe([]const u8, catalog.names());
        std.mem.sort([]const u8, names, {}, lessThan);
        return try columns(arena, names);
    }
    const real = if (name.len == 0)
        try library.folder(where)
    else if (try library.enter(name, where)) |found|
        try library.real(try arena.print("{s}/", .{found}))
    else
        null;
    var folder = std.Io.Dir.cwd().openDir(library.io, real orelse return null, .{ .iterate = true }) catch return null;
    defer folder.close(library.io);
    var folders: std.ArrayList([]const u8) = .empty;
    var files: std.ArrayList([]const u8) = .empty;
    var entries = folder.iterate();
    while (entries.next(library.io) catch null) |entry| {
        if (entry.name[0] == '.') continue;
        if (entry.kind == .directory) {
            try folders.append(arena, try arena.print("{s}/", .{entry.name}));
        } else try files.append(arena, try arena.dupe(u8, entry.name));
    }
    std.mem.sort([]const u8, folders.items, {}, lessThan);
    std.mem.sort([]const u8, files.items, {}, lessThan);
    try folders.appendSlice(arena, files.items);
    return try columns(arena, folders.items);
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.ascii.lessThanIgnoreCase(a, b);
}

/// Ordered down each column.
fn columns(arena: std.mem.Allocator, names: []const []const u8) error{OutOfMemory}![]const []const u8 {
    if (names.len == 0) return &.{};
    var longest: usize = 0;
    for (names) |name| longest = @max(longest, name.len);
    const across = @max(1, (width + 2) / (longest + 2));
    const down = std.math.divCeil(usize, names.len, across) catch unreachable;
    const lines = try arena.alloc([]const u8, down);
    for (lines, 0..) |*line, row| {
        var text: std.ArrayList(u8) = .empty;
        var at = row;
        while (at < names.len) : (at += down) {
            try text.appendNTimes(arena, ' ', at / down * (longest + 2) - text.items.len);
            try text.appendSlice(arena, names[at]);
        }
        line.* = text.items;
    }
    return lines;
}
