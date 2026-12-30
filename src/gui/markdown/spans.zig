//! The marks inside a line of Markdown: bold, code, links, and images.
const std = @import("std");

/// A stretch of text with one look.
pub const Span = struct {
    text: []const u8,
    bold: bool = false,
    code: bool = false,
    /// Where a link leads, or the file of an image, as written.
    target: ?[]const u8 = null,
    /// The text stands for an image.
    image: bool = false,
};

const Look = struct { bold: bool = false, target: ?[]const u8 = null };

/// The spans of `source`, which point into it.
pub fn parse(arena: std.mem.Allocator, source: []const u8) error{OutOfMemory}![]const Span {
    var list: std.ArrayList(Span) = .empty;
    try add(arena, &list, source, .{});
    return list.items;
}

/// All of the text without its marks.
pub fn plain(arena: std.mem.Allocator, source: []const u8) error{OutOfMemory}![]const u8 {
    var text: std.ArrayList(u8) = .empty;
    for (try parse(arena, source)) |span| try text.appendSlice(arena, span.text);
    return text.items;
}

fn put(arena: std.mem.Allocator, list: *std.ArrayList(Span), text: []const u8, look: Look) error{OutOfMemory}!void {
    if (text.len > 0) try list.append(arena, .{ .text = text, .bold = look.bold, .target = look.target });
}

fn add(arena: std.mem.Allocator, list: *std.ArrayList(Span), source: []const u8, outer: Look) error{OutOfMemory}!void {
    var look = outer;
    var from: usize = 0;
    var at: usize = 0;
    while (at < source.len) {
        const rest = source[at..];
        switch (source[at]) {
            '`' => if (std.mem.findScalarPos(u8, source, at + 1, '`')) |close| {
                try put(arena, list, source[from..at], look);
                try list.append(arena, .{ .text = source[at + 1 .. close], .bold = look.bold, .code = true, .target = look.target });
                at = close + 1;
                from = at;
                continue;
            },
            '*' => if (std.mem.startsWith(u8, rest, "**") and (look.bold or std.mem.find(u8, rest[2..], "**") != null)) {
                try put(arena, list, source[from..at], look);
                look.bold = !look.bold;
                at += 2;
                from = at;
                continue;
            },
            '\\' => if (rest.len > 1 and std.ascii.isPunctuation(rest[1])) {
                try put(arena, list, source[from..at], look);
                from = at + 1;
                at += 2;
                continue;
            },
            '<' => if (std.mem.startsWith(u8, rest, "<http")) if (std.mem.findScalar(u8, rest, '>')) |close| {
                try put(arena, list, source[from..at], look);
                try list.append(arena, .{ .text = rest[1..close], .bold = look.bold, .target = rest[1..close] });
                at += close + 1;
                from = at;
                continue;
            },
            '!', '[' => {
                const image = source[at] == '!';
                if (bracketed(rest[@intFromBool(image)..])) |found| {
                    try put(arena, list, source[from..at], look);
                    if (image) {
                        try list.append(arena, .{ .text = found.text, .target = found.target, .image = true });
                    } else try add(arena, list, found.text, .{ .bold = look.bold, .target = found.target });
                    at += @intFromBool(image) + found.length;
                    from = at;
                    continue;
                }
            },
            else => {},
        }
        at += 1;
    }
    try put(arena, list, source[from..], look);
}

const Bracketed = struct { text: []const u8, target: []const u8, length: usize };

/// `[text](target)` at the start of `source`.
fn bracketed(source: []const u8) ?Bracketed {
    if (source.len == 0 or source[0] != '[') return null;
    var depth: usize = 0;
    var coded = false;
    for (source, 0..) |byte, at| {
        if (byte == '`') coded = !coded;
        if (coded) continue;
        if (byte == '[') depth += 1;
        if (byte != ']') continue;
        depth -= 1;
        if (depth > 0) continue;
        if (at + 1 >= source.len or source[at + 1] != '(') return null;
        const close = std.mem.findScalarPos(u8, source, at + 2, ')') orelse return null;
        return .{ .text = source[1..at], .target = source[at + 2 .. close], .length = close + 1 };
    }
    return null;
}
