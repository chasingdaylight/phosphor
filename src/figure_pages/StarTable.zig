//! The star table as the figure pages show it: the rows of
//! `../data/stars.csv` from south to north, with the names and the marks of
//! the sources, which `../sky/Stars.zig` does not keep.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const Csv = @import("../sky/Csv.zig");
const Stars = @import("../sky/Stars.zig");

const StarTable = @This();

pub const Error = error{ OutOfMemory, StarWithoutPlace };

pub const Star = struct {
    hr: u32,
    hd: u32,
    /// Degrees, for the year 2000.
    ra: f64,
    dec: f64,
    mag: f64,
    /// Alpha is 1; 0 for none.
    bayer: u32,
    /// Which of several stars with the letter it is, as in the table.
    bayer_index: []const u8,
    flamsteed: []const u8,
    constellation: []const u8,
    name: []const u8,
    meaning: []const u8,
    /// The names after the first.
    other_names: []const []const u8,
    /// Where the place, the magnitude, and the name are from.
    marks: [mark_columns.len][]const u8,
};

const mark_columns = [_][]const u8{ "angles_from", "magnitude_from", "name_from" };

/// A star and how far it is from a place, in degrees.
pub const NearbyStar = struct { distance: f64, star: *const Star };

/// From south to north.
all: []const Star,
by_hr: std.AutoHashMapUnmanaged(u32, *const Star),
by_hd: std.AutoHashMapUnmanaged(u32, *const Star),
/// The same table as the program reads it, to find stars by name.
sky_stars: Stars,

/// The built-in table.
pub fn init(arena: std.mem.Allocator) Error!StarTable {
    return parse(arena, @embedFile("../data/stars.csv"));
}

/// The texts must live as long as the table.
pub fn parse(arena: std.mem.Allocator, bytes: []const u8) Error!StarTable {
    var list: std.ArrayList(Star) = .empty;
    var csv: Csv = .init(bytes);
    while (csv.next()) {
        var others: std.ArrayList([]const u8) = .empty;
        for (csv.names, csv.cells) |column, cell| {
            if (cell.len > 0 and isOtherName(column)) try others.append(arena, cell);
        }
        var star: Star = .{
            .hr = csv.integer("hr"),
            .hd = csv.integer("hd"),
            .ra = csv.number("ra_deg") orelse return error.StarWithoutPlace,
            .dec = csv.number("dec_deg") orelse return error.StarWithoutPlace,
            .mag = csv.number("vmag") orelse return error.StarWithoutPlace,
            .bayer = csv.integer("bayer"),
            .bayer_index = csv.text("bayer_index"),
            .flamsteed = csv.text("flamsteed"),
            .constellation = csv.text("constellation"),
            .name = csv.text("name"),
            .meaning = csv.text("meaning"),
            .other_names = others.items,
            .marks = undefined,
        };
        for (&star.marks, mark_columns) |*mark, column| mark.* = csv.text(column);
        try list.append(arena, star);
    }
    // Stars of one declination stay in the order of the file.
    std.mem.sort(Star, list.items, {}, southOf);
    var table: StarTable = .{ .all = list.items, .by_hr = .empty, .by_hd = .empty, .sky_stars = try .parse(arena, bytes) };
    for (table.all) |*star| {
        try table.by_hr.put(arena, star.hr, star);
        try table.by_hd.put(arena, star.hd, star);
    }
    return table;
}

/// `name_2`, `name_3`, and so on.
fn isOtherName(column: []const u8) bool {
    const prefix = "name_";
    if (!std.mem.startsWith(u8, column, prefix) or column.len == prefix.len) return false;
    return std.mem.findNone(u8, column[prefix.len..], "0123456789") == null;
}

fn southOf(_: void, a: Star, b: Star) bool {
    return a.dec < b.dec;
}

fn compareNorth(north: f64, star: Star) std.math.Order {
    return std.math.order(north, star.dec);
}

/// A star by its name, as `Stars.find` reads it.
pub fn find(table: *const StarTable, name: []const u8) ?*const Star {
    const star = table.sky_stars.find(name) orelse return null;
    return table.by_hr.get(star.hr);
}

/// The stars less than `reach` degrees from a place, from south to north.
pub const Within = struct {
    remaining: []const Star,
    ra: f64,
    dec: f64,
    reach: f64,

    pub fn next(iterator: *Within) ?NearbyStar {
        while (iterator.remaining.len > 0) {
            const star = &iterator.remaining[0];
            if (star.dec >= iterator.dec + iterator.reach) return null;
            iterator.remaining = iterator.remaining[1..];
            const east = @mod(star.ra - iterator.ra + 180, 360) - 180;
            const distance = std.math.hypot(east * @cos(std.math.degreesToRadians(iterator.dec)), star.dec - iterator.dec);
            if (distance < iterator.reach) return .{ .distance = distance, .star = star };
        }
        return null;
    }
};

pub fn within(table: *const StarTable, ra: f64, dec: f64, reach: f64) Within {
    const first = std.sort.upperBound(Star, table.all, dec - reach, compareNorth);
    return .{ .remaining = table.all[first..], .ra = ra, .dec = dec, .reach = reach };
}

/// The star that a figure must have at a place: a bright one that is near.
pub fn at(table: *const StarTable, ra: f64, dec: f64) ?*const Star {
    var best: ?*const Star = null;
    var min_cost = std.math.inf(f64);
    var nearby = table.within(ra, dec, figure_pages_constants.search_radius);
    while (nearby.next()) |it| {
        const cost = it.star.mag + figure_pages_constants.magnitudes_per_degree * it.distance;
        if (cost >= min_cost) continue;
        min_cost = cost;
        best = it.star;
    }
    return best;
}

/// The star that is meant, where a set has a faint one beside it. Not one of
/// `figure_stars`, the stars of the figure, but for the brighter part of a double.
pub fn intendedStar(table: *const StarTable, star: *const Star, figure_stars: []const u32) *const Star {
    var best = star;
    var nearby = table.within(star.ra, star.dec, figure_pages_constants.meant[figure_pages_constants.meant.len - 1].reach);
    while (nearby.next()) |it| {
        if (it.star.mag >= best.mag) continue;
        const in_figure = std.mem.findScalar(u32, figure_stars, it.star.hr) != null;
        for (figure_pages_constants.meant) |rule| {
            if (it.distance >= rule.reach or star.mag - it.star.mag < rule.brighter) continue;
            if (rule.brighter != 0 and in_figure) continue;
            best = it.star;
            break;
        }
    }
    return best;
}
