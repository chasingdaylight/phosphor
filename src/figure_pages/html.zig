//! Text as HTML has it.
const std = @import("std");

/// With `quotes`, the text can be the value of an attribute too.
pub fn escape(writer: *std.Io.Writer, text: []const u8, quotes: bool) std.Io.Writer.Error!void {
    for (text) |byte| switch (byte) {
        '&' => try writer.writeAll("&amp;"),
        '<' => try writer.writeAll("&lt;"),
        '>' => try writer.writeAll("&gt;"),
        '"' => try writer.writeAll(if (quotes) "&quot;" else "\""),
        '\'' => try writer.writeAll(if (quotes) "&#x27;" else "'"),
        else => try writer.writeByte(byte),
    };
}

/// A line of Markdown: its marks for code become elements, and so do the
/// addresses in angle brackets.
pub fn writeMarkdownLine(writer: *std.Io.Writer, text: []const u8) std.Io.Writer.Error!void {
    var rest = text;
    while (rest.len > 0) {
        if (rest[0] == '`') {
            if (std.mem.findScalarPos(u8, rest, 1, '`')) |end| {
                if (end > 1) {
                    try writer.writeAll("<code>");
                    try writeLinkedText(writer, rest[1..end]);
                    try writer.writeAll("</code>");
                    rest = rest[end + 1 ..];
                    continue;
                }
            }
        }
        const next = std.mem.findScalarPos(u8, rest, 1, '`') orelse rest.len;
        try writeLinkedText(writer, rest[0..next]);
        rest = rest[next..];
    }
}

/// Text outside code marks, or between them.
fn writeLinkedText(writer: *std.Io.Writer, text: []const u8) std.Io.Writer.Error!void {
    var rest = text;
    while (std.mem.findScalar(u8, rest, '<')) |open| {
        const address = addressAt(rest[open + 1 ..]) orelse {
            try escape(writer, rest[0 .. open + 1], false);
            rest = rest[open + 1 ..];
            continue;
        };
        try escape(writer, rest[0..open], false);
        try writer.writeAll("<a href=\"");
        try escape(writer, address, false);
        try writer.writeAll("\">");
        try escape(writer, address, false);
        try writer.writeAll("</a>");
        rest = rest[open + address.len + 2 ..];
    }
    try escape(writer, rest, false);
}

/// The address that a text begins with, if `>` ends it.
fn addressAt(text: []const u8) ?[]const u8 {
    if (!std.mem.startsWith(u8, text, "http://") and !std.mem.startsWith(u8, text, "https://")) return null;
    const scheme = std.mem.find(u8, text, "://").? + 3;
    const end = std.mem.findAnyPos(u8, text, scheme + 1, "> \t\r\n") orelse return null;
    return if (text[end] == '>') text[0..end] else null;
}
