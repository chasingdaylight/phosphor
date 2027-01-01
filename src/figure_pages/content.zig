//! What the editor and the gallery page show of the sets of figures.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const Csv = @import("../sky/Csv.zig");
const json = @import("json.zig");
const names = @import("names.zig");
const regions = @import("regions.zig");
const sets = @import("sets.zig");
const StarTable = @import("StarTable.zig");

const Star = StarTable.Star;

pub const Error = names.Error || regions.Error;

pub const Figure = struct {
    key: []const u8,
    /// The Latin name, or that of an asterism.
    name: []const u8,
    english: []const u8,
    asterism: bool,
};

pub const Content = struct {
    /// The first is the one that the gallery page has.
    sets: []const sets.Set,
    /// The constellations by their Latin names, then the asterisms.
    figures: []const Figure,
    /// The stars that a page draws, from south to north.
    shown: []const *const Star,
    borders: json.Value,
    sky: json.Value,
    labels: json.Value,
    languages: json.Value,
    names: json.Value,
};

/// The lines of a figure in a set; empty if the set lacks it.
pub fn linesOf(arena: std.mem.Allocator, set: sets.Set, figure: Figure) error{OutOfMemory}!json.Value {
    const lines = set.of(figure.key);
    const list = try arena.alloc(json.Value, lines.len);
    for (list, lines) |*pair, line| pair.* = .{ .list = try arena.dupe(json.Value, &.{ json.whole(line[0]), json.whole(line[1]) }) };
    return .{ .list = list };
}

/// What a page says of a figure, before its lines.
pub fn figureObject(arena: std.mem.Allocator, figure: Figure) error{OutOfMemory}!json.Object {
    var object: json.Object = .empty;
    try object.append(arena, .{ .name = "key", .value = json.text(figure.key) });
    try object.append(arena, .{ .name = "name", .value = json.text(figure.name) });
    try object.append(arena, .{ .name = "english", .value = json.text(figure.english) });
    try object.append(arena, .{ .name = "asterism", .value = .{ .truth = figure.asterism } });
    return object;
}

pub fn content(arena: std.mem.Allocator, stars: *const StarTable, all_sets: []const sets.Set) Error!Content {
    const figures = try listFigures(arena);
    var used: std.AutoHashMapUnmanaged(u32, void) = .empty;
    var groups: std.ArrayList(regions.Group) = .empty;
    for (figures) |figure| {
        var ends: std.ArrayList(u32) = .empty;
        for (all_sets) |set| {
            for (set.of(figure.key)) |line| try ends.appendSlice(arena, &line);
        }
        for (ends.items) |hr| try used.put(arena, hr, {});
        if (figure.asterism) try groups.append(arena, .{ .name = figure.key, .stars = try unique(arena, ends.items) });
    }
    const borders = try regions.builtIn(arena);
    const labeled = try regions.labels(arena, stars, borders, groups.items);
    for (labeled) |it| {
        for (it.stars) |star| try used.put(arena, star.hr, {});
    }
    var shown: std.ArrayList(*const Star) = .empty;
    for (stars.all) |*star| {
        if (star.mag <= figure_pages_constants.faintest or used.contains(star.hr)) try shown.append(arena, star);
    }
    const languages = try names.languages(arena);
    return .{
        .sets = all_sets,
        .figures = figures,
        .shown = shown.items,
        .borders = try bordersValue(arena, borders),
        .sky = try skyValue(arena, shown.items),
        .labels = try labelsValue(arena, labeled),
        .languages = try languagesValue(arena, languages),
        .names = try namesValue(arena, stars, shown.items, languages),
    };
}

fn listFigures(arena: std.mem.Allocator) error{OutOfMemory}![]const Figure {
    var figures: std.ArrayList(Figure) = .empty;
    var csv: Csv = .init(@embedFile("../data/constellations.csv"));
    while (csv.next()) try figures.append(arena, .{
        .key = try sets.figureName(arena, csv.text("name")),
        .name = csv.text("latin"),
        .english = csv.text("english"),
        .asterism = false,
    });
    std.mem.sort(Figure, figures.items, {}, byName);
    for (figure_pages_constants.asterisms) |it| try figures.append(arena, .{ .key = it.key, .name = it.name, .english = "", .asterism = true });
    return figures.items;
}

fn byName(_: void, a: Figure, b: Figure) bool {
    return std.mem.order(u8, a.name, b.name) == .lt;
}

fn unique(arena: std.mem.Allocator, numbers: []const u32) error{OutOfMemory}![]const u32 {
    var found: std.ArrayList(u32) = .empty;
    for (numbers) |it| {
        if (std.mem.findScalar(u32, found.items, it) == null) try found.append(arena, it);
    }
    return found.items;
}

fn bordersValue(arena: std.mem.Allocator, borders: []const regions.Region) error{OutOfMemory}!json.Value {
    const object = try arena.alloc(json.Value.Entry, borders.len);
    for (object, borders) |*entry, region| {
        const rings = try arena.alloc(json.Value, region.rings.len);
        for (rings, region.rings) |*ring, points| {
            const list = try arena.alloc(json.Value, points.len);
            for (list, points) |*pair, point| pair.* = .{ .list = try arena.dupe(json.Value, &.{ .{ .number = point[0] }, .{ .number = point[1] } }) };
            ring.* = .{ .list = list };
        }
        entry.* = .{ .name = region.name, .value = .{ .list = rings } };
    }
    return .{ .object = object };
}

fn skyValue(arena: std.mem.Allocator, shown: []const *const Star) error{OutOfMemory}!json.Value {
    const list = try arena.alloc(json.Value, shown.len);
    for (list, shown) |*row, star| row.* = .{ .list = try arena.dupe(json.Value, &.{
        json.whole(star.hr),
        .{ .number = star.ra },
        .{ .number = star.dec },
        .{ .number = star.mag },
    }) };
    return .{ .list = list };
}

fn labelsValue(arena: std.mem.Allocator, labeled: []const regions.Labeled) error{OutOfMemory}!json.Value {
    const object = try arena.alloc(json.Value.Entry, labeled.len);
    for (object, labeled) |*entry, it| {
        const list = try arena.alloc(json.Value, it.stars.len);
        for (list, it.stars) |*row, star| {
            const word = try regions.designation(arena, star);
            row.* = .{ .list = try arena.dupe(json.Value, &.{
                json.whole(star.hr),
                json.text(word[0]),
                json.text(word[1]),
                json.text(star.constellation),
            }) };
        }
        entry.* = .{ .name = it.name, .value = .{ .list = list } };
    }
    return .{ .object = object };
}

/// The languages by their abbreviations.
fn languagesValue(arena: std.mem.Allocator, languages: []const names.Language) error{OutOfMemory}!json.Value {
    const object = try arena.alloc(json.Value.Entry, languages.len);
    for (object, languages) |*entry, it| entry.* = .{ .name = it.short, .value = json.text(it.name) };
    return .{ .object = object };
}

/// Of each named star, the first name, then the others; each with its
/// meaning and the languages it is from.
fn namesValue(arena: std.mem.Allocator, stars: *const StarTable, shown: []const *const Star, languages: []const names.Language) names.Error!json.Value {
    const first = try names.firstTags(arena, languages);
    const others = try names.otherNames(arena, stars, languages);
    var object: json.Object = .empty;
    for (shown) |star| {
        if (star.name.len == 0) continue;
        var list: json.List = .empty;
        try list.append(arena, try nameValue(arena, star.name, star.meaning, first.get(star.name) orelse &.{}));
        for (others.get(star.hr) orelse &.{}) |other| try list.append(arena, try nameValue(arena, other.name, other.meaning, other.languages));
        try object.append(arena, .{ .name = try arena.print("{d}", .{star.hr}), .value = .{ .list = list.items } });
    }
    return .{ .object = object.items };
}

fn nameValue(arena: std.mem.Allocator, name: []const u8, meaning: []const u8, tags: []const []const u8) error{OutOfMemory}!json.Value {
    const list = try arena.alloc(json.Value, tags.len);
    for (list, tags) |*tag, it| tag.* = json.text(it);
    return .{ .list = try arena.dupe(json.Value, &.{ json.text(name), json.text(meaning), .{ .list = list } }) };
}
