//! The gallery page: its template, and the page with the data of one set.
//! The editor exports the same page from the browser; see `export.js` in
//! `tools/figures`.
const std = @import("std");
const content = @import("content.zig");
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

/// The page without its data. `made` says where the page is from, and
/// `origins` are the sources as HTML.
pub fn template(arena: std.mem.Allocator, origins: []const u8, made: []const u8) error{OutOfMemory}![]const u8 {
    return filled(arena, page_template, &.{
        .{ marks.made, try arena.print("<!--\n{s}\n-->", .{made}) },
        .{ marks.sources, origins },
        .{ marks.style, style },
        .{ marks.script, script },
    });
}

/// Puts each text in the place of its mark, wherever the mark is by then.
pub fn filled(arena: std.mem.Allocator, page_text: []const u8, texts: []const [2][]const u8) error{OutOfMemory}![]const u8 {
    var text = page_text;
    for (texts) |pair| text = try std.mem.replaceOwned(u8, arena, text, pair[0], pair[1]);
    return text;
}

/// The page with the first of the sets, with line ends of one byte.
pub fn page(arena: std.mem.Allocator, found: content.Content, origins: []const u8, made: []const u8) json.Error![]const u8 {
    var figures: json.List = .empty;
    for (found.figures) |figure| {
        var object = try content.about(arena, figure);
        try object.append(arena, .{ .name = "lines", .value = try content.linesOf(arena, found.sets[0], figure) });
        try figures.append(arena, .{ .object = object.items });
    }
    // What export.js puts into the page, in its order.
    const values = [_]json.Value.Entry{
        .{ .name = "SKY", .value = found.sky },
        .{ .name = "LABELS", .value = found.labels },
        .{ .name = "LANGUAGES", .value = found.languages },
        .{ .name = "NAMES", .value = found.names },
        .{ .name = "BORDERS", .value = found.borders },
        .{ .name = "FIGURES", .value = .{ .list = figures.items } },
    };
    var data: std.Io.Writer.Allocating = .init(arena);
    try json.constants(arena, &data.writer, &values);
    const text = try template(arena, origins, made);
    const at = std.mem.find(u8, text, marks.data) orelse return plain(arena, text);
    return plain(arena, try std.mem.concat(arena, u8, &.{ text[0..at], data.written(), text[at + marks.data.len ..] }));
}

/// Without the carriage returns that a file may have.
pub fn plain(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const u8 {
    return std.mem.replaceOwned(u8, arena, text, "\r", "");
}
