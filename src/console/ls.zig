//! The output of `ls`: the names in a folder, in columns.
const std = @import("std");
const catalog = @import("../objects/catalog.zig");
const Library = @import("../show/Library.zig");

/// Blanks between columns.
const gap = 2;

/// The lines that list the folder `name`, or the folder of `where` if there
/// is no name, at most `width` characters across if possible. Null if there is no such folder.
pub fn listFolder(arena: std.mem.Allocator, library: *Library, name: []const u8, where: Library.Where, width: usize) error{OutOfMemory}!?[]const []const u8 {
    if (library.onlyBuiltIn() and std.ascii.eqlIgnoreCase(std.mem.trimEnd(u8, name, "/"), "ad:")) {
        const names = try arena.dupe([]const u8, catalog.names());
        std.mem.sort([]const u8, names, {}, lessThan);
        return try columns(arena, names, width);
    }
    const real = if (name.len == 0)
        try library.folder(where)
    else if (try library.resolveDirectory(name, where)) |found|
        try library.realPath(try arena.print("{s}/", .{found}))
    else
        null;
    var folder = std.Io.Dir.cwd().openDir(library.io, real orelse return null, .{ .iterate = true }) catch return null;
    defer folder.close(library.io);
    var names: std.ArrayList([]const u8) = .empty;
    var entries = folder.iterate();
    while (entries.next(library.io) catch null) |entry| {
        if (entry.name[0] == '.') continue;
        try names.append(arena, if (entry.kind == .directory) try arena.print("{s}/", .{entry.name}) else try arena.dupe(u8, entry.name));
    }
    std.mem.sort([]const u8, names.items, {}, lessThan);
    return try columns(arena, names.items, width);
}

/// The slash of a folder does not count.
fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.ascii.lessThanIgnoreCase(std.mem.trimEnd(u8, a, "/"), std.mem.trimEnd(u8, b, "/"));
}

/// As `ls` does on Linux: down each column, in as few lines as fit, and each
/// column as wide as its longest name.
pub fn columns(arena: std.mem.Allocator, names: []const []const u8, width: usize) error{OutOfMemory}![]const []const u8 {
    if (names.len == 0) return &.{};
    var rows: usize = 1;
    while (rows < names.len and widthOf(names, rows) > width) rows += 1;
    const lines = try arena.alloc(std.ArrayList(u8), rows);
    @memset(lines, .empty);
    var start: usize = 0;
    var column: usize = 0;
    while (column < names.len) : (column += rows) {
        const part = names[column..@min(column + rows, names.len)];
        for (part, lines[0..part.len]) |name, *line| {
            try line.appendNTimes(arena, ' ', start - line.items.len);
            try line.appendSlice(arena, name);
        }
        start += longest(part) + gap;
    }
    const result = try arena.alloc([]const u8, rows);
    for (result, lines) |*text, line| text.* = line.items;
    return result;
}

/// The characters across for columns of `rows` names.
fn widthOf(names: []const []const u8, rows: usize) usize {
    var width: usize = 0;
    var column: usize = 0;
    while (column < names.len) : (column += rows) width += longest(names[column..@min(column + rows, names.len)]) + gap;
    return width - gap;
}

fn longest(names: []const []const u8) usize {
    var max_length: usize = 0;
    for (names) |name| max_length = @max(max_length, name.len);
    return max_length;
}
