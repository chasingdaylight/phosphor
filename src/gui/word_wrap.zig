//! Cuts text into lines of a monospaced font.
const std = @import("std");

/// Characters, not bytes.
pub fn lengthOf(text: []const u8) usize {
    return std.unicode.utf8CountCodepoints(text) catch text.len;
}

/// What takes one column.
pub const Unit = enum { characters, bytes };

/// The lines of a text, each at most `columns` characters. Breaks at
/// blanks; a word longer than a line is cut. A text that fits is one line
/// as it is, even if it is empty. The blanks at a break are in no line, and
/// those that begin the text stay with its first word.
pub const Lines = struct {
    remaining: ?[]const u8,
    columns: usize,
    /// Bytes for text that `Canvas.text` draws, one column each.
    unit: Unit = .characters,

    pub fn init(text: []const u8, columns: usize) Lines {
        return .{ .remaining = text, .columns = columns };
    }

    /// A slice of the text.
    pub fn next(lines: *Lines) ?[]const u8 {
        const remaining = lines.remaining orelse return null;
        const end = lines.endOf(remaining);
        if (end == remaining.len) {
            lines.remaining = null;
            return remaining;
        }
        const indent = @min(std.mem.findNone(u8, remaining, " ") orelse remaining.len, end);
        const cut = if (remaining[end] == ' ') end else if (std.mem.findScalarLast(u8, remaining[indent..end], ' ')) |blank| indent + blank else end;
        const after = std.mem.trimStart(u8, remaining[cut..], " ");
        lines.remaining = if (after.len > 0) after else null;
        return std.mem.trimEnd(u8, remaining[0..cut], " ");
    }

    /// The byte where the character after the last column begins. Text of
    /// no more bytes than columns is not looked at.
    fn endOf(lines: *const Lines, remaining: []const u8) usize {
        if (remaining.len <= lines.columns) return remaining.len;
        if (lines.unit == .bytes) return lines.columns;
        var end: usize = 0;
        for (0..lines.columns) |_| {
            if (end >= remaining.len) break;
            end += std.unicode.utf8ByteSequenceLength(remaining[end]) catch 1;
        }
        return @min(end, remaining.len);
    }
};
