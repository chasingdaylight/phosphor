//! Lays out a table as lines of a monospaced font: aligned columns, with long
//! cells wrapped inside their column.
const std = @import("std");
const word_wrap = @import("../word_wrap.zig");

const lengthOf = word_wrap.lengthOf;

/// Blanks between columns.
const gap = 2;
/// No column gets narrower than this by wrapping.
const min_width = 8;

/// A part of a cell in a line: blanks, then text, which is a slice of the
/// cell unless it is the rule under the names.
pub const Piece = struct { blanks: usize, text: []const u8 };

/// The lines of the table, at most `limit` characters across if the columns
/// allow it. `rows` has plain text; the first row has the column names.
pub fn lines(arena: std.mem.Allocator, rows: []const []const []const u8, limit: usize) error{OutOfMemory}![]const []const Piece {
    var count: usize = 0;
    for (rows) |row| count = @max(count, row.len);
    if (count == 0) return &.{};
    const widths = try arena.alloc(usize, count);
    @memset(widths, 1);
    // What each column needs so that no word is cut.
    const floors = try arena.alloc(usize, count);
    @memset(floors, min_width);
    for (rows) |row| for (row, widths[0..row.len], floors[0..row.len]) |cell, *width, *floor| {
        width.* = @max(width.*, lengthOf(cell));
        var words = std.mem.tokenizeScalar(u8, cell, ' ');
        while (words.next()) |word| floor.* = @max(floor.*, lengthOf(word));
    };
    if (total(widths) > limit) narrow(widths, floors, limit);
    var out: std.ArrayList([]const Piece) = .empty;
    var wrapped = false;
    const cells = try arena.alloc([]const []const u8, count);
    for (rows, 0..) |row, number| {
        var row_lines: usize = 1;
        for (cells, widths, 0..) |*cell, width, column| {
            cell.* = try wrap(arena, if (column < row.len) row[column] else "", width);
            row_lines = @max(row_lines, cell.len);
        }
        wrapped = wrapped or row_lines > 1;
        // Wrapped rows need air between them.
        if (number > 1 and wrapped) try out.append(arena, &.{});
        for (0..row_lines) |part| {
            var line: std.ArrayList(Piece) = .empty;
            var used: usize = 0;
            var column_start: usize = 0;
            for (cells, widths) |cell, width| {
                if (part < cell.len and cell[part].len > 0) {
                    try line.append(arena, .{ .blanks = column_start - used, .text = cell[part] });
                    used = column_start + lengthOf(cell[part]);
                }
                column_start += width + gap;
            }
            try out.append(arena, line.items);
        }
        if (number == 0) {
            const rule = try arena.alloc(u8, total(widths));
            @memset(rule, '-');
            try out.append(arena, try arena.dupe(Piece, &.{.{ .blanks = 0, .text = rule }}));
        }
    }
    return out.items;
}

/// Each column keeps its floor, and the columns share the rest of `limit` by
/// how much more they would like. `widths` has what each would like.
fn narrow(widths: []usize, floors: []const usize, limit: usize) void {
    var excess: usize = 0;
    var available = limit -| (widths.len - 1) * gap;
    var neediest: usize = 0;
    for (widths, floors, 0..) |width, floor, column| {
        if (width -| floor > widths[neediest] -| floors[neediest]) neediest = column;
        excess += width -| floor;
        available -|= @min(width, floor);
    }
    var assigned: usize = 0;
    for (widths, floors) |*width, floor| {
        const extra = if (excess > 0) available * (width.* -| floor) / excess else 0;
        width.* = @min(width.*, floor) + extra;
        assigned += extra;
    }
    // What the division left over goes to the column that lacks the most.
    if (excess > 0) widths[neediest] += available - assigned;
}

fn total(widths: []const usize) usize {
    var sum: usize = (widths.len - 1) * gap;
    for (widths) |width| sum += width;
    return sum;
}

/// Breaks at blanks; a word longer than the width is cut.
fn wrap(arena: std.mem.Allocator, text: []const u8, width: usize) error{OutOfMemory}![]const []const u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    var wrapped_lines: word_wrap.Lines = .init(text, width);
    while (wrapped_lines.next()) |line| try parts.append(arena, line);
    return parts.items;
}
