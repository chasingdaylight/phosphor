//! The sets of figures that are not in the repository: those of the IAU and
//! of Stellarium, which the editor shows beside the built-in ones.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const Csv = @import("../sky/Csv.zig");
const Cache = @import("Cache.zig");
const sets = @import("sets.zig");
const StarTable = @import("StarTable.zig");

const Star = StarTable.Star;

/// Wikidata answers with a table.
const csv_accept_headers = [_]std.http.Header{.{ .name = "Accept", .value = "text/csv, */*" }};

/// The figures of the IAU and Sky & Telescope, as traced by O. Frohn. Each
/// corner is a place, for which the table must have a star.
pub fn iau(arena: std.mem.Allocator, stars: *const StarTable, cache: Cache) !sets.Chains {
    return iauOf(arena, stars, try cache.text(arena, figure_pages_constants.cache.iau_lines, figure_pages_constants.iau_lines, &.{}));
}

pub fn iauOf(arena: std.mem.Allocator, stars: *const StarTable, text: []const u8) !sets.Chains {
    const Features = struct {
        features: []const struct {
            id: []const u8,
            geometry: struct { coordinates: []const []const [2]f64 },
        },
    };
    const parsed = try std.json.parseFromSliceLeaky(Features, arena, text, .{ .ignore_unknown_fields = true });
    var chains: sets.Chains = .empty;
    for (parsed.features) |feature| {
        // Serpens has two parts.
        const figure = try sets.figureName(arena, feature.id[0..@min(feature.id.len, 3)]);
        const entry = try chains.getOrPutValue(arena, figure, .empty);
        for (feature.geometry.coordinates) |line| {
            const chain = try arena.alloc(u32, line.len);
            for (chain, line) |*hr, corner| {
                const star = stars.at(@mod(corner[0], 360), corner[1]) orelse {
                    std.log.err("{s}: no star at a corner", .{feature.id});
                    return error.NoStarAtCorner;
                };
                hr.* = star.hr;
            }
            try entry.value_ptr.append(arena, chain);
        }
    }
    return chains;
}

/// The western figures of Stellarium 0.19.2, whose stars have Hipparcos
/// numbers; Wikidata is asked for their HR or HD numbers, or their places.
pub fn stellarium(arena: std.mem.Allocator, stars: *const StarTable, cache: Cache) !sets.Chains {
    var rows: std.ArrayList([]const []const u8) = .empty;
    var wanted: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.tokenizeAny(u8, try cache.text(arena, figure_pages_constants.cache.stellarium_lines, figure_pages_constants.stellarium_lines, &.{}), "\r\n");
    while (lines.next()) |line| {
        var words: std.ArrayList([]const u8) = .empty;
        var each = std.mem.tokenizeAny(u8, line, " \t");
        while (each.next()) |word| try words.append(arena, word);
        // The name, the number of lines, and their ends.
        if (words.items.len <= 3 or words.items[0][0] == '#') continue;
        try rows.append(arena, words.items);
        for (words.items[2..]) |hip| {
            _ = std.fmt.parseInt(u32, hip, 10) catch return error.BadHipparcosNumber;
            if (!containsString(wanted.items, hip)) try wanted.append(arena, hip);
        }
    }
    std.mem.sort([]const u8, wanted.items, {}, lowerNumber);

    var by_hip: std.StringHashMapUnmanaged(u32) = .empty;
    var batch: usize = 0;
    while (batch * figure_pages_constants.stars_per_query < wanted.items.len) : (batch += 1) {
        const first = batch * figure_pages_constants.stars_per_query;
        const batch_numbers = wanted.items[first..@min(first + figure_pages_constants.stars_per_query, wanted.items.len)];
        var csv: Csv = .init(try fetchWikidataRows(arena, cache, batch, batch_numbers));
        while (csv.next()) {
            const star = try starOfRow(stars, &csv) orelse continue;
            var words = std.mem.tokenizeAny(u8, csv.text("hip"), " \t");
            _ = words.next();
            const entry = try by_hip.getOrPut(arena, words.next() orelse return error.BadAnswer);
            if (!entry.found_existing) entry.value_ptr.* = star.hr;
        }
    }
    for (wanted.items) |hip| {
        if (!by_hip.contains(hip)) std.log.warn("the table lacks a star of Stellarium: HIP {s}", .{hip});
    }

    var chains: sets.Chains = .empty;
    for (rows.items) |row| {
        const entry = try chains.getOrPutValue(arena, try sets.figureName(arena, row[0]), .empty);
        var at: usize = 2;
        while (at + 1 < row.len) : (at += 2) {
            const a = by_hip.get(row[at]) orelse continue;
            const b = by_hip.get(row[at + 1]) orelse continue;
            try entry.value_ptr.append(arena, try arena.dupe(u32, &.{ a, b }));
        }
    }
    return chains;
}

fn containsString(list: []const []const u8, word: []const u8) bool {
    return for (list) |it| {
        if (std.mem.eql(u8, it, word)) break true;
    } else false;
}

fn lowerNumber(_: void, a: []const u8, b: []const u8) bool {
    return (std.fmt.parseInt(u32, a, 10) catch 0) < (std.fmt.parseInt(u32, b, 10) catch 0);
}

/// What Wikidata says of these Hipparcos numbers, as a table.
fn fetchWikidataRows(arena: std.mem.Allocator, cache: Cache, batch: usize, batch_numbers: []const []const u8) ![]const u8 {
    var list: std.ArrayList(u8) = .empty;
    for (batch_numbers, 0..) |hip, i| try list.print(arena, "{s}\"HIP {s}\"", .{ if (i > 0) " " else "", hip });
    var address: std.Io.Writer.Allocating = .init(arena);
    try address.writer.writeAll(figure_pages_constants.wikidata ++ "?query=");
    try std.Uri.Component.percentEncode(&address.writer, try arena.print(figure_pages_constants.hipparcos_query, .{list.items}), isUnreserved);
    return cache.text(arena, try arena.print(figure_pages_constants.cache.hipparcos, .{batch}), address.written(), &csv_accept_headers);
}

fn isUnreserved(byte: u8) bool {
    return std.ascii.isAlphanumeric(byte) or byte == '-' or byte == '.' or byte == '_' or byte == '~';
}

/// The star of a row of an answer: by its HR number, its HD number, or its
/// place.
fn starOfRow(stars: *const StarTable, csv: *const Csv) error{BadAnswer}!?*const Star {
    inline for (.{ "hr", "hd" }, .{ &stars.by_hr, &stars.by_hd }) |column, those| {
        if (numberOf(csv.text(column))) |number| {
            if (those.get(number)) |star| return star;
        }
    }
    if (csv.text("ra").len == 0) return null;
    return stars.at(csv.number("ra") orelse return error.BadAnswer, csv.number("dec") orelse return error.BadAnswer);
}

/// The number after `HR` or `HD`.
fn numberOf(name: []const u8) ?u32 {
    if (!std.mem.startsWith(u8, name, "HR ") and !std.mem.startsWith(u8, name, "HD ")) return null;
    const digits = name[3 .. std.mem.findNonePos(u8, name, 3, "0123456789") orelse name.len];
    return std.fmt.parseInt(u32, digits, 10) catch null;
}
