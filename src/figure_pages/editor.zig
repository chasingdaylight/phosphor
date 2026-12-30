//! The page to look at and edit the figures: the built-in set beside those
//! of the IAU and of Stellarium, and any sets of the user.
const std = @import("std");
const tunable = @import("../constants/figure_pages.zig");
const Cache = @import("Cache.zig");
const content = @import("content.zig");
const credits = @import("credits.zig");
const html = @import("html.zig");
const json = @import("json.zig");
const outside = @import("outside.zig");
const sets = @import("sets.zig");
const StarTable = @import("StarTable.zig");
const templates = @import("templates.zig");
const viewer = @import("viewer.zig");

const page_template = templates.joined(&.{"page.html"});
const style = templates.joined(&.{ templates.shared_style, "page.css" });
const script = templates.joined(&(templates.shared_scripts ++ .{ "view.js", "drawing.js", "lines.js", "editor.js", "gallery.js", "export.js", "page.js" }));

const license_mark = "<!-- license -->";
/// The comment at the top of a page that the editor exports.
const exported = "Exported from the figure editor of Phosphor, which zig build figure-editor makes.";

/// A set of the user: a text like `../data/figures.txt`.
pub const Own = struct { name: []const u8, text: []const u8 };

pub const Page = struct {
    text: []const u8,
    figures: usize,
    sets: []const sets.Set,
};

pub fn page(arena: std.mem.Allocator, cache: Cache, own: []const Own) !Page {
    const stars: StarTable = try .init(arena);
    var all: std.array_hash_map.String(sets.Lines) = .empty;
    try all.put(arena, tunable.own_set, try sets.tidy(arena, &stars, try sets.builtIn(arena, &stars), true));
    try all.put(arena, "IAU", try sets.tidy(arena, &stars, try outside.iau(arena, &stars, cache), false));
    try all.put(arena, "Stellarium", try sets.tidy(arena, &stars, try outside.stellarium(arena, &stars, cache), false));
    for (own) |it| {
        const exact = std.mem.eql(u8, it.name, tunable.own_set);
        try all.put(arena, it.name, try sets.tidy(arena, &stars, try sets.listed(arena, &stars, it.text), exact));
    }
    const list = try arena.alloc(sets.Set, all.count());
    for (list, all.keys(), all.values()) |*set, name, lines| set.* = .{ .name = name, .lines = lines };
    const found = try content.content(arena, &stars, list);

    var origins: std.Io.Writer.Allocating = .init(arena);
    try credits.page(arena, &origins.writer, found.shown);
    var names: json.List = .empty;
    for (list) |set| try names.append(arena, json.text(set.name));
    var figures: json.List = .empty;
    for (found.figures) |figure| {
        var in_sets: json.Object = .empty;
        for (list) |set| {
            if (set.of(figure.key).len == 0) continue;
            try in_sets.append(arena, .{ .name = set.name, .value = try content.linesOf(arena, set, figure) });
        }
        var object = try content.about(arena, figure);
        try object.append(arena, .{ .name = "sets", .value = .{ .object = in_sets.items } });
        try figures.append(arena, .{ .object = object.items });
    }
    const values = [_]json.Value.Entry{
        .{ .name = "SETS", .value = .{ .list = names.items } },
        .{ .name = "FIGURES", .value = .{ .list = figures.items } },
        .{ .name = "BORDERS", .value = found.borders },
        .{ .name = "SKY", .value = found.sky },
        .{ .name = "LABELS", .value = found.labels },
        .{ .name = "LANGUAGES", .value = found.languages },
        .{ .name = "NAMES", .value = found.names },
        // The page that the editor exports; its data is put in there.
        .{ .name = "VIEWER", .value = json.text(try viewer.plain(arena, try viewer.template(arena, origins.written(), exported))) },
    };
    var scripts: std.Io.Writer.Allocating = .init(arena);
    try json.constants(arena, &scripts.writer, &values);
    try scripts.writer.print("\n{s}", .{script});
    var license: std.Io.Writer.Allocating = .init(arena);
    const terms = try cache.text(arena, tunable.cache.iau_license, tunable.iau_license, &.{});
    try html.escape(&license.writer, std.mem.trim(u8, try viewer.plain(arena, terms), " \t\n"), true);
    const text = try viewer.filled(arena, page_template, &.{
        .{ license_mark, license.written() },
        .{ viewer.marks.style, style },
        .{ viewer.marks.script, scripts.written() },
    });
    return .{ .text = try viewer.plain(arena, text), .figures = found.figures.len, .sets = list };
}
