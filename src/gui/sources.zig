//! The sources of the built-in data, as the window shows them: the table
//! `../data/sources.csv` and the notes `../data/sources.md` as plain text. In
//! the table, sources link to their pages, terms to the licenses, and the
//! marks at the end of a row to its notes.
const std = @import("std");
const Csv = @import("../sky/Csv.zig");
const licenses = @import("licenses.zig");
const notes = @import("notes.zig");

pub const table = @embedFile("../data/sources.csv");
pub const markdown = @embedFile("../data/sources.md");

/// The columns shown, and their names in the window.
pub const columns = [_][]const u8{ "category", "data", "source", "terms" };
const header_row = "Category\tData\tSource\tTerms\tNotes";

pub const Table = struct { text: []const u8, links: []const notes.Link };

/// Tabs between the columns, a blank line after their names, and the note
/// numbers of the row in the last column.
pub fn buildTable(arena: std.mem.Allocator) error{OutOfMemory}!Table {
    var builder: notes.TextBuilder = .{};
    var links: std.ArrayList(notes.Link) = .empty;
    try builder.add(arena, header_row ++ "\r\r");
    var csv: Csv = .init(table);
    while (csv.next()) {
        for (columns, 0..) |name, column| {
            if (column > 0) try builder.add(arena, "\t");
            const span = try builder.addSpan(arena, csv.text(name));
            if (targetOf(&csv, name)) |target| try links.append(arena, .{ .span = span, .target = target });
        }
        var keys = std.mem.tokenizeScalar(u8, csv.text("notes"), ' ');
        var gap: []const u8 = "\t";
        while (keys.next()) |key| {
            const note = notes.find(markdown, key) orelse continue;
            try builder.add(arena, gap);
            gap = " ";
            const span = try builder.addSpan(arena, try arena.print("[{d}]", .{note + 1}));
            try links.append(arena, .{ .span = span, .target = .{ .note = note } });
        }
        try builder.add(arena, "\r");
    }
    return .{ .text = builder.text.items, .links = links.items };
}

/// What a column of the row links to.
fn targetOf(csv: *const Csv, column: []const u8) ?notes.Target {
    if (std.mem.eql(u8, column, "source")) {
        const address = csv.text("url");
        return if (address.len > 0) .{ .address = address } else null;
    }
    if (!std.mem.eql(u8, column, "terms")) return null;
    return .{ .license = licenses.find(csv.text("license")) orelse return null };
}

pub fn toNotes(arena: std.mem.Allocator) error{OutOfMemory}!notes.Notes {
    return notes.toPlainText(arena, markdown, true);
}
