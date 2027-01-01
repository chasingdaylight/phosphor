//! The rows that one line of a text pane takes, for `TextView.zig`: broken at
//! blanks by `word_wrap.zig`, one column for each byte. The blanks at a break
//! are in no row.
const std = @import("std");
const word_wrap = @import("word_wrap.zig");

/// The bytes of the line that a row shows.
pub const Span = struct { start: usize, end: usize };

fn linesOf(text: []const u8, columns: usize) word_wrap.Lines {
    return .{ .remaining = text, .columns = columns, .unit = .bytes };
}

/// At least one. A line that fits is not read.
pub fn count(text: []const u8, columns: usize) usize {
    if (text.len <= columns) return 1;
    var lines = linesOf(text, columns);
    var rows: usize = 0;
    while (lines.next()) |_| rows += 1;
    return rows;
}

/// Fills `spans` with the rows from `first` on, and returns how many there
/// are.
pub fn fill(text: []const u8, columns: usize, first: usize, spans: []Span) usize {
    var lines = linesOf(text, columns);
    var row: usize = 0;
    while (row < first + spans.len) : (row += 1) {
        const line = lines.next() orelse break;
        if (row < first) continue;
        const start = @intFromPtr(line.ptr) - @intFromPtr(text.ptr);
        spans[row - first] = .{ .start = start, .end = start + line.len };
    }
    return row -| first;
}
