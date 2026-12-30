//! Splits Markdown into its blocks: headings, paragraphs, list items, code,
//! and tables. Only what the pages of Phosphor use.
const std = @import("std");

pub const Block = union(enum) {
    heading: struct { level: u8, text: []const u8 },
    paragraph: []const u8,
    /// The lines of a fenced block, as written.
    code: []const []const u8,
    item: Item,
    /// Rows of cells; the first row has the names of the columns.
    table: []const []const []const u8,
};

pub const Item = struct {
    /// How far it is indented, in steps of two blanks.
    depth: u8,
    /// The number as written, with its period; null for a bullet.
    number: ?[]const u8,
    text: []const u8,
};

const fence = "```";

pub fn parse(arena: std.mem.Allocator, markdown: []const u8) error{OutOfMemory}![]const Block {
    var blocks: std.ArrayList(Block) = .empty;
    var paragraph: std.ArrayList(u8) = .empty;
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, " \t\r");
        const text = std.mem.trimStart(u8, line, " ");
        const special = text.len == 0 or text[0] == '#' or text[0] == '|' or std.mem.startsWith(u8, text, fence) or itemOf(line) != null;
        if (!special) {
            if (paragraph.items.len > 0) try paragraph.append(arena, ' ');
            try paragraph.appendSlice(arena, text);
            continue;
        }
        if (paragraph.items.len > 0) {
            try blocks.append(arena, .{ .paragraph = try paragraph.toOwnedSlice(arena) });
        }
        if (text.len == 0) continue;
        if (std.mem.startsWith(u8, text, fence)) {
            var code: std.ArrayList([]const u8) = .empty;
            while (lines.next()) |inside| {
                const code_line = std.mem.trimEnd(u8, inside, "\r");
                if (std.mem.startsWith(u8, std.mem.trimStart(u8, code_line, " "), fence)) break;
                try code.append(arena, code_line);
            }
            try blocks.append(arena, .{ .code = code.items });
        } else if (text[0] == '|') {
            var rows: std.ArrayList([]const []const u8) = .empty;
            try addRow(arena, &rows, text);
            while (lines.peek()) |next| {
                const row = std.mem.trim(u8, next, " \t\r");
                if (row.len == 0 or row[0] != '|') break;
                try addRow(arena, &rows, row);
                _ = lines.next();
            }
            try blocks.append(arena, .{ .table = rows.items });
        } else if (itemOf(line)) |item| {
            try blocks.append(arena, .{ .item = item });
        } else {
            const level = text.len - std.mem.trimStart(u8, text, "#").len;
            try blocks.append(arena, .{ .heading = .{ .level = @intCast(@min(level, 6)), .text = std.mem.trim(u8, text[level..], " ") } });
        }
    }
    if (paragraph.items.len > 0) try blocks.append(arena, .{ .paragraph = paragraph.items });
    return blocks.items;
}

/// `- text` or `1. text`, perhaps indented.
fn itemOf(line: []const u8) ?Item {
    const text = std.mem.trimStart(u8, line, " ");
    const depth: u8 = @intCast(@min((line.len - text.len) / 2, 8));
    if (std.mem.startsWith(u8, text, "- ")) return .{ .depth = depth, .number = null, .text = std.mem.trimStart(u8, text[2..], " ") };
    var digits: usize = 0;
    while (digits < text.len and std.ascii.isDigit(text[digits])) digits += 1;
    if (digits == 0 or !std.mem.startsWith(u8, text[digits..], ". ")) return null;
    return .{ .depth = depth, .number = text[0 .. digits + 1], .text = std.mem.trimStart(u8, text[digits + 2 ..], " ") };
}

/// Adds the cells of a table row, unless it is the line under the names.
fn addRow(arena: std.mem.Allocator, rows: *std.ArrayList([]const []const u8), line: []const u8) error{OutOfMemory}!void {
    var cells: std.ArrayList([]const u8) = .empty;
    var is_rule = true;
    var in_code = false;
    var from: usize = 1;
    for (line, 0..) |byte, at| {
        if (byte == '`') in_code = !in_code;
        if (at == 0 or byte != '|' or in_code or line[at - 1] == '\\') continue;
        const cell = std.mem.trim(u8, line[from..at], " \t");
        is_rule = is_rule and cell.len > 0 and std.mem.findNone(u8, cell, "-:") == null;
        try cells.append(arena, cell);
        from = at + 1;
    }
    // A row may lack its last bar.
    const last = std.mem.trim(u8, line[@min(from, line.len)..], " \t");
    if (last.len > 0) {
        is_rule = false;
        try cells.append(arena, last);
    }
    if (!is_rule) try rows.append(arena, cells.items);
}
