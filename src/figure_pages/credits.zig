//! Where the data of the gallery page is from, as HTML: the rows of
//! `../data/sources.csv` that it uses, their notes, and their terms.
const std = @import("std");
const licenses = @import("../gui/licenses.zig");
const notes = @import("../gui/notes.zig");
const parse = @import("../gui/markdown/parse.zig");
const sources = @import("../gui/sources.zig");
const Csv = @import("../sky/Csv.zig");
const html = @import("html.zig");
const StarTable = @import("StarTable.zig");

pub const Error = std.Io.Writer.Error || error{ OutOfMemory, UnknownNote, UnknownLicense, UnsupportedMarkdown };

/// What the page does not show, of the data of the rows.
const unused = [_][]const u8{ "Distances (parallax)", "Distances (spectral)", "motions", "Spectral types", "Radial velocities", "Names (CJK)" };
/// The numbers and letters of all stars are from these two.
const default_marks = [_][]const u8{ "numbers", "wikidata" };
const categories = [_][]const u8{ "Stars", "Constellations" };
/// What the terms say on other data: a paragraph that is this, with the list
/// below it, and an item of a list that begins so.
const other_list = "The drawings acknowledge:";
const other_item = "The unnamed asteroids";
/// Before the heading of a section.
const heading = "## ";

/// A section of a Markdown file, under a heading of the second level.
const Section = struct { title: []const u8, text: []const u8 };

/// A row of the table that the page uses.
const Row = struct { category: []const u8, data: []const u8, source: []const u8, url: []const u8, terms: []const u8, license: []const u8, notes: []const u8 };

/// The table, the notes, and the terms for a page that shows `stars`.
pub fn page(arena: std.mem.Allocator, writer: *std.Io.Writer, stars: []const *const StarTable.Star) Error!void {
    const rows = try usedRows(arena, stars);
    try writer.writeAll("<table><thead><tr><th>Data</th><th>Source</th><th>Terms</th><th>Notes</th></tr></thead><tbody>\n");
    var used_notes: std.array_hash_map.String(void) = .empty;
    var terms: std.array_hash_map.String(void) = .empty;
    for (rows) |row| {
        try writer.print("<tr><td>{s}: ", .{row.category});
        try html.escape(writer, row.data, true);
        try writer.writeAll("</td><td>");
        if (row.url.len > 0) {
            try writer.writeAll("<a href=\"");
            try html.escape(writer, row.url, true);
            try writer.writeAll("\">");
        }
        try html.escape(writer, row.source, true);
        if (row.url.len > 0) try writer.writeAll("</a>");
        try writer.print("</td><td><a href=\"#\" data-to=\"terms-{s}\">", .{row.license});
        try html.escape(writer, row.terms, true);
        try writer.writeAll("</a></td><td>");
        var keys = std.mem.tokenizeAny(u8, row.notes, " \t");
        var count: usize = 0;
        while (keys.next()) |key| : (count += 1) {
            const note = section(sources.markdown, key) orelse return error.UnknownNote;
            if (count > 0) try writer.writeAll(", ");
            try writer.print("<a href=\"#\" data-to=\"note-{s}\">", .{key});
            try html.escape(writer, note.title, true);
            try writer.writeAll("</a>");
            try used_notes.put(arena, key, {});
        }
        try writer.writeAll("</td></tr>\n");
        try terms.put(arena, row.license, {});
    }
    try writer.writeAll("</tbody></table>\n<h2>Notes</h2>\n");
    for (used_notes.keys()) |key| {
        try writeSection(arena, writer, "note", key, section(sources.markdown, key) orelse return error.UnknownNote);
        try writer.writeByte('\n');
    }
    try writer.writeAll("<h2>Terms</h2>");
    for (terms.keys()) |key| {
        try writer.writeByte('\n');
        try writeSection(arena, writer, "terms", key, section(licenses.markdown, key) orelse return error.UnknownLicense);
    }
}

/// The rows on what the page shows of these stars.
fn usedRows(arena: std.mem.Allocator, stars: []const *const StarTable.Star) error{OutOfMemory}![]const Row {
    var marks: std.StringHashMapUnmanaged(void) = .empty;
    for (default_marks) |mark| try marks.put(arena, mark, {});
    for (stars) |star| {
        for (star.marks) |those| {
            var each = std.mem.tokenizeAny(u8, those, " \t");
            while (each.next()) |mark| try marks.put(arena, mark, {});
        }
    }
    var rows: std.ArrayList(Row) = .empty;
    var csv: Csv = .init(sources.table);
    while (csv.next()) {
        if (!containsString(&categories, csv.text("category"))) continue;
        if (csv.text("mark").len > 0) {
            var each = std.mem.tokenizeAny(u8, csv.text("mark"), " \t");
            const marked = while (each.next()) |mark| {
                if (marks.contains(mark)) break true;
            } else false;
            if (!marked) continue;
        }
        const all = csv.text("data");
        if (containsString(&unused, all)) continue;
        // A list, unless the commas are in brackets.
        var data: std.ArrayList(u8) = .empty;
        if (std.mem.findScalar(u8, all, '(') == null) {
            var each = std.mem.splitSequence(u8, all, ", ");
            while (each.next()) |it| {
                if (containsString(&unused, it)) continue;
                if (data.items.len > 0) try data.appendSlice(arena, ", ");
                try data.appendSlice(arena, it);
            }
        } else try data.appendSlice(arena, all);
        if (data.items.len == 0) continue;
        try rows.append(arena, .{
            .category = csv.text("category"),
            .data = data.items,
            .source = csv.text("source"),
            .url = csv.text("url"),
            .terms = csv.text("terms"),
            .license = csv.text("license"),
            .notes = csv.text("notes"),
        });
    }
    return rows.items;
}

fn containsString(list: []const []const u8, word: []const u8) bool {
    return for (list) |it| {
        if (std.mem.eql(u8, it, word)) break true;
    } else false;
}

/// The section whose heading of the second level has this key, as far as the
/// next heading of the first or second level. The last of several.
fn section(markdown: []const u8, key: []const u8) ?Section {
    var found: ?Section = null;
    var title: ?[]const u8 = null;
    var start: usize = 0;
    var at: usize = 0;
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    while (lines.next()) |line| : (at += line.len + 1) {
        const first = std.mem.startsWith(u8, line, "# ");
        if (!first and !std.mem.startsWith(u8, line, heading)) continue;
        if (title) |it| {
            if (notes.isKey(it, key)) found = .{ .title = it, .text = markdown[start..at] };
        }
        title = if (first) null else std.mem.trimEnd(u8, line[heading.len..], "\r");
        start = @min(at + line.len + 1, markdown.len);
    }
    if (title) |it| {
        if (notes.isKey(it, key)) found = .{ .title = it, .text = markdown[start..] };
    }
    return found;
}

/// A section as HTML, without what it says on other data.
fn writeSection(arena: std.mem.Allocator, writer: *std.Io.Writer, kind: []const u8, key: []const u8, it: Section) Error!void {
    try writer.print("<section id=\"{s}-{s}\"><h3>", .{ kind, key });
    try html.escape(writer, it.title, true);
    try writer.writeAll("</h3>\n");
    const blocks = try parse.parse(arena, it.text);
    var listed = false;
    var skipped = false;
    var count: usize = 0;
    for (blocks) |block| {
        const item: ?[]const u8 = switch (block) {
            .item => |one| if (one.depth > 0 or one.number != null) return error.UnsupportedMarkdown else one.text,
            .paragraph, .code => null,
            .heading, .table => return error.UnsupportedMarkdown,
        };
        if (item == null) skipped = block == .paragraph and std.mem.eql(u8, block.paragraph, other_list);
        if (skipped or (item != null and std.mem.startsWith(u8, item.?, other_item))) continue;
        if (listed and item == null) try writer.writeAll("</ul>");
        if (count > 0 and !(listed and item != null)) try writer.writeByte('\n');
        count += 1;
        if (item) |text| {
            if (!listed) try writer.writeAll("<ul>");
            try writer.writeAll("<li>");
            try html.writeMarkdownLine(writer, text);
            try writer.writeAll("</li>");
        } else switch (block) {
            .paragraph => |text| {
                try writer.writeAll("<p>");
                try html.writeMarkdownLine(writer, text);
                try writer.writeAll("</p>");
            },
            .code => |lines| {
                try writer.writeAll("<pre>");
                try html.escape(writer, std.mem.trim(u8, try std.mem.join(arena, "\n", lines), " \t\r\n"), false);
                try writer.writeAll("</pre>");
            },
            else => unreachable,
        }
        listed = item != null;
    }
    if (listed) try writer.writeAll("</ul>");
    try writer.writeAll("</section>");
}
