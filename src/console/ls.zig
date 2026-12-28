//! The output of `ls`: the names in a folder, in columns.
const std = @import("std");
const catalog = @import("../objects/catalog.zig");
const Library = @import("../show/Library.zig");

/// Blanks between columns.
const gap = 2;

/// The lines that list the folder `name`, or the folder of `where` if there
/// is no name, at most `width` characters across if possible. Null if there is no such folder.
pub fn of(arena: std.mem.Allocator, library: *Library, name: []const u8, where: Library.Where, width: usize) error{OutOfMemory}!?[]const []const u8 {
    if (library.onlyBuiltIn() and std.ascii.eqlIgnoreCase(std.mem.trimEnd(u8, name, "/"), "ad:")) {
        const names = try arena.dupe([]const u8, catalog.names());
        std.mem.sort([]const u8, names, {}, lessThan);
        return try columns(arena, names, width);
    }
    const real = if (name.len == 0)
        try library.folder(where)
    else if (try library.enter(name, where)) |found|
        try library.real(try arena.print("{s}/", .{found}))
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
fn columns(arena: std.mem.Allocator, names: []const []const u8, width: usize) error{OutOfMemory}![]const []const u8 {
    if (names.len == 0) return &.{};
    var down: usize = 1;
    while (down < names.len and widthOf(names, down) > width) down += 1;
    const lines = try arena.alloc(std.ArrayList(u8), down);
    @memset(lines, .empty);
    var start: usize = 0;
    var column: usize = 0;
    while (column < names.len) : (column += down) {
        const part = names[column..@min(column + down, names.len)];
        for (part, lines[0..part.len]) |name, *line| {
            try line.appendNTimes(arena, ' ', start - line.items.len);
            try line.appendSlice(arena, name);
        }
        start += longest(part) + gap;
    }
    const result = try arena.alloc([]const u8, down);
    for (result, lines) |*text, line| text.* = line.items;
    return result;
}

/// The characters across for columns of `down` names.
fn widthOf(names: []const []const u8, down: usize) usize {
    var width: usize = 0;
    var column: usize = 0;
    while (column < names.len) : (column += down) width += longest(names[column..@min(column + down, names.len)]) + gap;
    return width - gap;
}

fn longest(names: []const []const u8) usize {
    var most: usize = 0;
    for (names) |name| most = @max(most, name.len);
    return most;
}

test "ls: down the columns, each as wide as its longest name" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const names = [_][]const u8{ "a", "bb", "a_long_name", "d", "e", "f", "g" };
    for ([_]struct { usize, []const []const u8 }{
        .{ 80, &.{"a  bb  a_long_name  d  e  f  g"} },
        .{ 30, &.{"a  bb  a_long_name  d  e  f  g"} },
        .{ 29, &.{ "a   a_long_name  e  g", "bb  d            f" } },
        .{ 20, &.{ "a            d  g", "bb           e", "a_long_name  f" } },
        .{ 5, &names },
    }) |case| {
        const lines = try columns(arena.allocator(), &names, case[0]);
        try std.testing.expectEqual(case[1].len, lines.len);
        for (case[1], lines) |wanted, line| try std.testing.expectEqualStrings(wanted, line);
    }
}
