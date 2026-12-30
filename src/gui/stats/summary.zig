//! What data there is and how far off it is, as the window shows it: a table
//! of the data and where to change it, and notes with the details below.
const std = @import("std");
const boundaries = @import("../../objects/boundaries.zig");
const catalog = @import("../../objects/catalog.zig");
const figures = @import("../../objects/figures.zig");
const Name = @import("../../sky/Name.zig").Name;
const SmallBodies = @import("../../sky/SmallBodies.zig");
const Stars = @import("../../sky/Stars.zig");
const moons = @import("../../sky/moons.zig");
const Source = @import("../../sky/catalogs/source.zig").Source;
const Zones = @import("../../site/tz/Zones.zig");
const notes = @import("../notes.zig");
const accuracy = @import("accuracy.zig");
const StarErrors = @import("StarErrors.zig");

const Error = error{ OutOfMemory, WriteFailed };
const Writer = std.Io.Writer;

/// Length of each list of the worst.
const max_worst = 10;

/// What the program uses now.
pub const CurrentData = struct {
    stars: *const Stars,
    source: Source,
    slots: *const SmallBodies,
    /// Names for folders.
    aliases: usize,
    /// The object library folder; empty for the built-in objects alone.
    ad: []const u8,
    zones: *const Zones,
};

pub const Summary = struct { index: []const u8, links: []const notes.Link, notes: notes.Notes };

pub fn of(arena: std.mem.Allocator, current: *const CurrentData) error{OutOfMemory}!Summary {
    return build(arena, current) catch |err| switch (err) {
        // The writer writes only to memory.
        error.WriteFailed, error.OutOfMemory => error.OutOfMemory,
    };
}

fn build(arena: std.mem.Allocator, current: *const CurrentData) Error!Summary {
    var text: std.Io.Writer.Allocating = .init(arena);
    try writeNotes(arena, &text.writer, current);
    const markdown = text.written();
    const rows = [_]struct { []const u8, usize, []const u8, []const u8 }{
        .{ "Stars", current.stars.list.len, "File, Settings: another star catalog", "stars" },
        .{ "Names of stars", current.stars.names.len, "", "stars" },
        .{ "Constellations", figures.list.len - figures.non_constellations.len, "const... files in the object library", "constellations" },
        .{ "Other star patterns", figures.non_constellations.len, "The same", "constellations" },
        .{ "Planets, with Pluto", count(isPlanet), "", "solar-system" },
        .{ "Moons", count(isMoon), "", "solar-system" },
        .{ "Asteroids and comets of your own", SmallBodies.names.len, "File, Planet editor", "solar-system" },
        .{ "Standard objects", catalog.names().len, "File, Settings: the folder of the object library (ad:)", "standard-objects" },
        .{ "Names for folders", current.aliases, "File, Settings", "standard-objects" },
        .{ "Time zones", current.zones.zones.count(), "By itself, when there is a newer release", "time-zones" },
    };
    var index: notes.TextBuilder = .{};
    var links: std.ArrayList(notes.Link) = .empty;
    try index.add(arena, "What\tHow many\tWhere to change it\r\r");
    for (rows) |row| {
        const span = try index.addSpan(arena, row[0]);
        if (notes.find(markdown, row[3])) |note| try links.append(arena, .{ .span = span, .target = .{ .note = note } });
        try index.add(arena, try arena.print("\t{f}\t{s}\r", .{ grouped(row[1]), row[2] }));
    }
    try index.add(arena, "\r");
    for ([_][2][]const u8{ .{ "How far off the stars are", "errors-of-the-stars" }, .{ "Stars that are farthest off", "stars-that-are-farthest-off" }, .{ "Planets and moons that are farthest off", "solar-system" }, .{ "Objects least like a Digistar II's", "standard-objects" } }) |row| {
        const span = try index.addSpan(arena, row[0]);
        if (notes.find(markdown, row[1])) |note| try links.append(arena, .{ .span = span, .target = .{ .note = note } });
        try index.add(arena, "\r");
    }
    return .{ .index = std.mem.trimEnd(u8, index.text.items, "\r"), .links = links.items, .notes = try notes.toPlainText(arena, markdown, false) };
}

fn writeNotes(arena: std.mem.Allocator, out: *Writer, current: *const CurrentData) Error!void {
    try writeStars(arena, out, current);
    const errors: StarErrors = try .init(arena);
    try writeSteps(out, &errors, current.source);
    try writeWorst(arena, out, &errors);
    try writeConstellations(out);
    try writeBodies(arena, out, current.slots);
    try writeObjects(arena, out, current.ad);
    try out.print("\n## Time zones\n\nThe IANA Time Zone Database, release {s}, {s}. Names that stand for another zone are counted too.\n", .{
        current.zones.version, if (current.zones.origin == .built_in) "as it came with Phosphor" else "fetched since",
    });
}

fn writeStars(arena: std.mem.Allocator, out: *Writer, current: *const CurrentData) Error!void {
    const list = current.stars.list;
    try out.print("## Stars\n\nIn use\t{s}\n", .{current.source.title()});
    if (current.source != .sao) {
        const builtin_stars: Stars = try .init(arena);
        var replaced: usize = 0;
        if (builtin_stars.list.len == list.len) for (builtin_stars.list, list) |*a, *b| {
            replaced += @intFromBool(a.magnitude != b.magnitude or !std.meta.eql(a.place, b.place));
        };
        try out.print("With values from it\t{f}; the others have the built-in ones\n", .{grouped(replaced)});
    }
    var lettered: usize = 0;
    var numbered: usize = 0;
    var visible: usize = 0;
    for (list) |*star| {
        lettered += @intFromBool(star.bayer > 0);
        numbered += @intFromBool(star.flamsteed > 0);
        visible += @intFromBool(star.magnitude <= naked_eye);
    }
    try out.print("To magnitude {d}\t{f}\nWith a Bayer letter\t{f}\nWith a Flamsteed number\t{f}\n", .{ naked_eye, grouped(visible), grouped(lettered), grouped(numbered) });
    for ([_][2][]const u8{ .{ Stars.english, "English" }, .{ "chinese", "Chinese" }, .{ "japanese", "Japanese" }, .{ "korean", "Korean" } }) |language| {
        var named: usize = 0;
        var names: usize = 0;
        var last: ?u32 = null;
        for (current.stars.names) |name| {
            if (!std.mem.eql(u8, name.language, language[0])) continue;
            names += 1;
            // The names of a star follow each other.
            named += @intFromBool(last != name.hd);
            last = name.hd;
        }
        try out.print("With a name in {s}\t{f}, with {f} names\n", .{ language[1], grouped(named), grouped(names) });
    }
}

/// The faintest magnitude visible on a dark night.
const naked_eye = 6.5;

fn writeSteps(out: *Writer, errors: *const StarErrors, source: Source) Error!void {
    try out.writeAll("\n## Errors of the stars\n\nHow far the built-in stars are from where ESA's Hipparcos satellite has them. Each star has only a rough step, so this says how many are off by no more than a value and by more than the one before it. The last step has all beyond it too.");
    if (source != .sao) try out.print(" They are not those of {s}, which is in use.", .{source.title()});
    try out.writeAll("\n\nAt most\tPlace\n");
    for (StarErrors.Kind.place.steps()) |step| try out.print("{d} {s}\t{f}\n", .{ step, StarErrors.Kind.place.unit(), grouped(errors.count(.place, step)) });
    try out.print("Not known\t{f}\n\nAt most\tDistance\tLight\tMotion\n", .{grouped(errors.count(.place, null))});
    for (StarErrors.Kind.distance.steps()) |step| try out.print("{d} %\t{f}\t{f}\t{f}\n", .{ step, grouped(errors.count(.distance, step)), grouped(errors.count(.light, step)), grouped(errors.count(.motion, step)) });
    try out.print("Not known\t{f}\t{f}\t{f}\n\nThe same stars, measured exactly, and those of a Digistar II:\n\n", .{ grouped(errors.count(.distance, null)), grouped(errors.count(.light, null)), grouped(errors.count(.motion, null)) });
    try accuracy.writeStars(out);
}

fn writeWorst(arena: std.mem.Allocator, out: *Writer, errors: *const StarErrors) Error!void {
    try out.writeAll("\n## Stars that are farthest off\n\nOf stars with the same step the brighter come first. For double and variable stars it need not be a mistake: the two catalogs may mean another part of the pair, or another time.\n\nOver all, by a score from 0 to 100, made from what is known of each star:\n\nStar\tScore\tPlace\tDistance\tLight\tMotion\n");
    for (try errors.worst(arena, null, max_worst)) |row| {
        try out.print("{s}\t{d}", .{ row.name, row.score.? });
        for (std.enums.values(StarErrors.Kind)) |kind| {
            if (row.errors.get(kind)) |step| try out.print("\t{d} {s}", .{ step, kind.unit() }) else try out.writeAll("\t?");
        }
        try out.writeAll("\n");
    }
    for (std.enums.values(StarErrors.Kind)) |kind| {
        try out.print("\nBy {t}:\n\nStar\tAt most\tMagnitude\n", .{kind});
        for (try errors.worst(arena, kind, max_worst)) |row| try out.print("{s}\t{d} {s}\t{d}\n", .{ row.name, row.errors.get(kind).?, kind.unit(), row.magnitude });
    }
}

fn writeConstellations(out: *Writer) Error!void {
    var chains: figures.ChainReader = .init;
    var lines: usize = 0;
    while (chains.next()) |chain| {
        var stars = chain.stars;
        while (stars.next()) |_| lines += 1;
        lines -= 1;
    }
    var borders: boundaries.BorderReader = .init;
    var parts: usize = 0;
    while (borders.next()) |_| parts += 1;
    try out.print("\n## Constellations\n\nFigures\t{f} lines, also as figures that move with their stars\nBoundaries\tof all {d}, in {f} parts; a Digistar II has none\nNames\tLatin, English, Chinese, Japanese, and Korean\n", .{ grouped(lines), boundaries.names.len - 1, grouped(parts) });
}

fn writeBodies(arena: std.mem.Allocator, out: *Writer, slots: *const SmallBodies) Error!void {
    var changed: usize = 0;
    for (slots.list, SmallBodies.defaults) |slot, default_slot| changed += @intFromBool(!std.meta.eql(slot.orbit, default_slot.orbit));
    try out.print("\n## Solar system\n\nThe Sun, {d} planets, {d} moons, Halley's comet, and {d} asteroids and comets of your own, of which {d} have another orbit than Phosphor came with.\n\nHow far from where JPL's Horizons has them, as seen from the Earth, 1900 to 2100, and comets while they are near; the worst first:\n\n", .{ count(isPlanet), count(isMoon), SmallBodies.names.len, changed });
    try accuracy.writeBodies(arena, out, false, max_worst);
    try out.writeAll("\nThe moons, as seen from their planets, 1960 to 2040; 90 degrees is no better than a guess:\n\n");
    try accuracy.writeBodies(arena, out, true, max_worst);
}

fn writeObjects(arena: std.mem.Allocator, out: *Writer, ad: []const u8) Error!void {
    try out.print("\n## Standard objects\n\n{d} are built in. ", .{catalog.names().len});
    if (ad.len > 0) try out.print("Those in {s} come before them.", .{ad}) else try out.writeAll("No folder is set for an object library, so they are the only ones.");
    try out.print("\n\nOf {d} that were compared with those of a Digistar II, these are least like it. Alike is 1 for the same picture; light and size are 1 for as much. Some differ on purpose: ours are from newer data (moon, milkyway, radsph, gamma300) or without a mistake of the original (m42, xray).\n\n", .{accuracy.modelCount()});
    try accuracy.writeModels(arena, out, max_worst);
}

fn isPlanet(name: Name) bool {
    return @backingInt(name) >= @backingInt(Name.mercury) and @backingInt(name) <= @backingInt(Name.pluto);
}

fn isMoon(name: Name) bool {
    return moons.parentOf(name) != null;
}

fn count(comptime predicate: fn (Name) bool) usize {
    var found: usize = 0;
    for (std.enums.values(Name)) |name| found += @intFromBool(predicate(name));
    return found;
}

/// With commas between thousands.
fn grouped(value: usize) std.fmt.Alt(usize, writeGrouped) {
    return .{ .data = value };
}

fn writeGrouped(value: usize, out: *Writer) Writer.Error!void {
    if (value < 1000) return out.print("{d}", .{value});
    try writeGrouped(value / 1000, out);
    try out.print(",{d:0>3}", .{value % 1000});
}
