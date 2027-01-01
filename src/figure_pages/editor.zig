//! The page to look at and edit the figures: the built-in set beside those
//! of the IAU and of Stellarium, and any sets of the user.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const Cache = @import("Cache.zig");
const content = @import("content.zig");
const credits = @import("credits.zig");
const html = @import("html.zig");
const json = @import("json.zig");
const external_sets = @import("external_sets.zig");
const font_face = @import("font_face.zig");
const sets = @import("sets.zig");
const StarTable = @import("StarTable.zig");
const templates = @import("templates.zig");
const viewer = @import("viewer.zig");

const page_template = templates.joined(&.{"page.html"});
const style = templates.joined(&.{ templates.shared_style, "page.css" });
const script = templates.joined(&(templates.shared_scripts ++ .{ "view.js", "drawing.js", "lines.js", "editor.js", "gallery.js", "export.js", "page.js" }));

const license_mark = "<!-- license -->";
/// The comment at the top of a page that the editor exports.
const exported_comment = "Exported from the figure editor of Phosphor, which zig build figure-editor makes.";

/// A set of the user: a text like `../data/figures.txt`.
pub const UserSet = struct { name: []const u8, text: []const u8 };

pub const Page = struct {
    text: []const u8,
    figures: usize,
    sets: []const sets.Set,
};

pub fn page(arena: std.mem.Allocator, cache: Cache, user_sets: []const UserSet) !Page {
    const stars: StarTable = try .init(arena);
    var all: std.array_hash_map.String(sets.Lines) = .empty;
    try all.put(arena, figure_pages_constants.own_set, try sets.linesOfChains(arena, &stars, try sets.builtIn(arena, &stars), true));
    try all.put(arena, "IAU", try sets.linesOfChains(arena, &stars, try external_sets.iau(arena, &stars, cache), false));
    try all.put(arena, "Stellarium", try sets.linesOfChains(arena, &stars, try external_sets.stellarium(arena, &stars, cache), false));
    for (user_sets) |it| {
        const exact = std.mem.eql(u8, it.name, figure_pages_constants.own_set);
        try all.put(arena, it.name, try sets.linesOfChains(arena, &stars, try sets.fromText(arena, &stars, it.text), exact));
    }
    const list = try arena.alloc(sets.Set, all.count());
    for (list, all.keys(), all.values()) |*set, name, lines| set.* = .{ .name = name, .lines = lines };
    const page_content = try content.content(arena, &stars, list);

    var credits_html: std.Io.Writer.Allocating = .init(arena);
    try credits.page(arena, &credits_html.writer, page_content.shown);
    var names: json.List = .empty;
    for (list) |set| try names.append(arena, json.text(set.name));
    var figures: json.List = .empty;
    for (page_content.figures) |figure| {
        var in_sets: json.Object = .empty;
        for (list) |set| {
            if (set.of(figure.key).len == 0) continue;
            try in_sets.append(arena, .{ .name = set.name, .value = try content.linesOf(arena, set, figure) });
        }
        var object = try content.figureObject(arena, figure);
        try object.append(arena, .{ .name = "sets", .value = .{ .object = in_sets.items } });
        try figures.append(arena, .{ .object = object.items });
    }
    const values = [_]json.Value.Entry{
        .{ .name = "SETS", .value = .{ .list = names.items } },
        .{ .name = "FIGURES", .value = .{ .list = figures.items } },
        .{ .name = "BORDERS", .value = page_content.borders },
        .{ .name = "SKY", .value = page_content.sky },
        .{ .name = "LABELS", .value = page_content.labels },
        .{ .name = "LANGUAGES", .value = page_content.languages },
        .{ .name = "NAMES", .value = page_content.names },
        // The page that the editor exports; its data is put in there.
        .{ .name = "VIEWER", .value = json.text(try viewer.stripCarriageReturns(arena, try viewer.template(arena, credits_html.written(), exported_comment))) },
    };
    var scripts: std.Io.Writer.Allocating = .init(arena);
    try json.constants(arena, &scripts.writer, &values);
    try scripts.writer.print("\n{s}", .{script});
    var license: std.Io.Writer.Allocating = .init(arena);
    const terms = try cache.text(arena, figure_pages_constants.cache.iau_license, figure_pages_constants.iau_license, &.{});
    try html.escape(&license.writer, std.mem.trim(u8, try viewer.stripCarriageReturns(arena, terms), " \t\n"), true);
    const text = try viewer.fillMarks(arena, page_template, &.{
        .{ license_mark, license.written() },
        .{ viewer.marks.style, try std.mem.concat(arena, u8, &.{ try font_face.rule(arena), style }) },
        .{ viewer.marks.script, scripts.written() },
    });
    return .{ .text = try viewer.stripCarriageReturns(arena, text), .figures = page_content.figures.len, .sets = list };
}
