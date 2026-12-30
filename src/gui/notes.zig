//! Turns Markdown notes, each under a second-level heading, into plain text
//! for a window that can go to each.
const std = @import("std");

/// A part of a text, in UTF-16 units; a line end counts as one.
pub const Span = struct { start: usize = 0, end: usize = 0 };
/// A part of a text that leads to a note or a license, counted from 0, or to
/// a web page.
pub const Link = struct {
    span: Span,
    target: Target,
};
pub const Target = union(enum) { note: usize, license: usize, address: []const u8 };

pub const Notes = struct {
    text: []const u8,
    /// Where the heading of each note is.
    headings: []const Span,
    /// The addresses in the text.
    links: []const Link,
};

/// The words at a span of a text.
pub fn spanText(text: []const u8, span: Span) []const u8 {
    return text[byteOf(text, span.start)..byteOf(text, span.end)];
}

/// The byte at which a UTF-16 unit of a text begins; the length of the text
/// if it has no such unit.
pub fn byteOf(text: []const u8, unit: usize) usize {
    var at: usize = 0;
    var units: usize = 0;
    while (at < text.len and units < unit) {
        const length = std.unicode.utf8ByteSequenceLength(text[at]) catch 1;
        units += if (length == 4) 2 else 1;
        at += length;
    }
    return @min(at, text.len);
}

/// A text being built, which knows its length on the screen.
pub const TextBuilder = struct {
    text: std.ArrayList(u8) = .empty,
    units: usize = 0,

    pub fn add(builder: *TextBuilder, arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}!void {
        try builder.text.appendSlice(arena, text);
        builder.units += std.unicode.calcUtf16LeLen(text) catch text.len;
    }

    /// Adds words and returns where they are.
    pub fn addSpan(builder: *TextBuilder, arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Span {
        const start = builder.units;
        try builder.add(arena, text);
        return .{ .start = start, .end = builder.units };
    }
};

/// Removes the Markdown marks that these files use, and the title, which the
/// window has. `numbered` puts a number before each heading.
pub fn toPlainText(arena: std.mem.Allocator, markdown: []const u8, numbered: bool) error{OutOfMemory}!Notes {
    var builder: TextBuilder = .{};
    var headings: std.ArrayList(Span) = .empty;
    var links: std.ArrayList(Link) = .empty;
    var fenced = false;
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (std.mem.startsWith(u8, line, "```")) {
            fenced = !fenced;
            continue;
        }
        if (std.mem.startsWith(u8, line, "# ") or (line.len == 0 and builder.units == 0)) continue;
        if (fenced) {
            try builder.add(arena, line);
        } else if (titleOf(line)) |title| {
            const heading = if (numbered) try arena.print("[{d}] {s}", .{ headings.items.len + 1, title }) else title;
            try headings.append(arena, try builder.addSpan(arena, heading));
        } else try addPlain(&builder, &links, arena, line);
        try builder.add(arena, "\r");
    }
    return .{ .text = std.mem.trimEnd(u8, builder.text.items, "\r"), .headings = headings.items, .links = links.items };
}

/// Adds a line without code marks and the brackets around an address.
fn addPlain(builder: *TextBuilder, links: *std.ArrayList(Link), arena: std.mem.Allocator, line: []const u8) error{OutOfMemory}!void {
    var remaining = line;
    var address = false;
    while (std.mem.findAny(u8, remaining, "`<>")) |at| {
        const mark = switch (remaining[at]) {
            '<' => std.mem.startsWith(u8, remaining[at + 1 ..], "http"),
            '>' => address,
            else => true,
        };
        const span = try builder.addSpan(arena, remaining[0 .. at + @intFromBool(!mark)]);
        if (remaining[at] == '>' and mark) try links.append(arena, .{ .span = span, .target = .{ .address = remaining[0..at] } });
        if (remaining[at] != '`') address = remaining[at] == '<' and mark;
        remaining = remaining[at + 1 ..];
    }
    try builder.add(arena, remaining);
}

/// The name of a note if the line begins one.
fn titleOf(line: []const u8) ?[]const u8 {
    return if (std.mem.startsWith(u8, line, "## ")) line[3..] else null;
}

/// Index of the note with this key, from 0. The key is the heading in lower
/// case, with hyphens for spaces and without other marks.
pub fn find(markdown: []const u8, key: []const u8) ?usize {
    var count: usize = 0;
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    while (lines.next()) |raw| {
        const title = titleOf(std.mem.trimEnd(u8, raw, "\r")) orelse continue;
        if (isKey(title, key)) return count;
        count += 1;
    }
    return null;
}

/// Whether a heading has this key.
pub fn isKey(title: []const u8, key: []const u8) bool {
    var at: usize = 0;
    for (title) |byte| {
        const letter = switch (byte) {
            ' ' => '-',
            'A'...'Z', 'a'...'z', '0'...'9', '-' => std.ascii.toLower(byte),
            else => continue,
        };
        if (at == key.len or key[at] != letter) return false;
        at += 1;
    }
    return at == key.len;
}
