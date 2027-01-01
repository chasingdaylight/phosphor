//! The gallery page: its template, and the page with the data of one set.
//! The editor exports the same page from the browser; see `export.js` in
//! `tools/figures`.
const std = @import("std");
const content = @import("content.zig");
const font_face = @import("font_face.zig");
const json = @import("json.zig");
const templates = @import("templates.zig");

const page_template = templates.joined(&.{"viewer/viewer.html"});
const style = templates.joined(&.{ templates.shared_style, "viewer/viewer.css" });
const script = templates.joined(&(templates.shared_scripts ++ .{ "viewer/sphere.js", "viewer/viewer.js" }));

/// What a template has where the page gets a text.
pub const marks = struct {
    pub const made = "<!-- made -->";
    pub const sources = "<!-- sources -->";
    pub const style = "/* style */";
    pub const script = "/* script */";
    pub const data = "/* data */";
};

/// The page without its data. `header_comment` says where the page is from, and
/// `credits_html` are the sources as HTML.
pub fn template(arena: std.mem.Allocator, credits_html: []const u8, header_comment: []const u8) error{OutOfMemory}![]const u8 {
    return fillMarks(arena, page_template, &.{
        .{ marks.made, try arena.print("<!--\n{s}\n-->", .{header_comment}) },
        .{ marks.sources, credits_html },
        .{ marks.style, try std.mem.concat(arena, u8, &.{ try font_face.rule(arena), style }) },
        .{ marks.script, script },
    });
}

/// Puts each text in the place of its mark, wherever the mark is by then.
pub fn fillMarks(arena: std.mem.Allocator, page_text: []const u8, texts: []const [2][]const u8) error{OutOfMemory}![]const u8 {
    var text = page_text;
    for (texts) |pair| text = try std.mem.replaceOwned(u8, arena, text, pair[0], pair[1]);
    return text;
}

/// The page with the first of the sets, with line ends of one byte.
pub fn page(arena: std.mem.Allocator, page_content: content.Content, credits_html: []const u8, header_comment: []const u8) json.Error![]const u8 {
    var figures: json.List = .empty;
    for (page_content.figures) |figure| {
        var object = try content.figureObject(arena, figure);
        try object.append(arena, .{ .name = "lines", .value = try content.linesOf(arena, page_content.sets[0], figure) });
        try figures.append(arena, .{ .object = object.items });
    }
    // What export.js puts into the page, in its order.
    const values = [_]json.Value.Entry{
        .{ .name = "SKY", .value = page_content.sky },
        .{ .name = "LABELS", .value = page_content.labels },
        .{ .name = "LANGUAGES", .value = page_content.languages },
        .{ .name = "NAMES", .value = page_content.names },
        .{ .name = "BORDERS", .value = page_content.borders },
        .{ .name = "FIGURES", .value = .{ .list = figures.items } },
    };
    var data: std.Io.Writer.Allocating = .init(arena);
    try json.constants(arena, &data.writer, &values);
    const text = try template(arena, credits_html, header_comment);
    const at = std.mem.find(u8, text, marks.data) orelse return stripCarriageReturns(arena, text);
    return stripCarriageReturns(arena, try std.mem.concat(arena, u8, &.{ text[0..at], data.written(), text[at + marks.data.len ..] }));
}

/// Without the carriage returns that a file may have.
pub fn stripCarriageReturns(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const u8 {
    return std.mem.replaceOwned(u8, arena, text, "\r", "");
}
