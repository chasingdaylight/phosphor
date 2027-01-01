//! The stars: their places, motions, brightness, and names. The built-in ones
//! are from `../data/stars.csv`, which `tools/star_table.py` makes from the
//! Bright Star Catalogue, the SAO Star Catalog, the Henry Draper Catalogue,
//! and Wikidata; `../data/sources.csv` has the sources and their terms:
//!
//! - `ra_deg`, `dec_deg`, `distance_ly`: the place in the year 2000
//! - `vx`, `vy`, `vz`: light years in 1000 years, on the axes of the models
//! - `vmag`: the magnitude
//! - `hr`, `hd`, `sao`, `gc`: the catalog numbers, empty for none
//! - `flamsteed`, `bayer`, `bayer_index`, `constellation`: the Flamsteed
//!   number, the Bayer letter by its number, and which of several it is
//!
//! - `angles_from` and the like: the sources, by their marks in
//!   `../data/sources.csv`; not read by the program
//! - `name`, `chinese`, `japanese`, `korean`: the name to show in each
//!   language; other names are in `name_2`, `name_3`, and so on
//! - `meaning`: of `name`, empty if not known; not read by the program
//! - `angles_error` and the like: how far off the star is at most, in rough
//!   steps; not read by the program
const std = @import("std");
const physical = @import("../constants/physical.zig");
const stars_constants = @import("../constants/stars.zig");
const star_matching = @import("../constants/star_matching.zig").library;
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const Csv = @import("Csv.zig");

const Stars = @This();

pub const Star = struct {
    /// Light years, on the axes of the models.
    place: vec.Vec,
    /// Light years in 1000 years, on the same axes.
    velocity: vec.Vec,
    magnitude: f64,
    /// As in the table, `A1V`; empty for none.
    spectral: []const u8 = "",
    hr: u32,
    hd: u32,
    sao: u32,
    gc: u32,
    flamsteed: u32 = 0,
    /// Alpha is 1.
    bayer: u32 = 0,
    /// Of the constellation; empty if it has neither of the two.
    constellation: []const u8 = "",
};

/// The column of the names for `show ... star english`.
pub const english = "name";
/// A name and its column. The first name of a star in a column is the one to
/// show.
pub const NameEntry = struct { name: []const u8, hd: u32, language: []const u8 = english };
const name_columns = [_][]const u8{ english, "chinese", "japanese", "korean" };

/// The direction of a star, with length 1.
const StarDirection = struct { direction: vec.Vec, star: *const Star };

/// In file order.
list: []const Star = &.{},
/// The same, from south to north.
by_declination: []const StarDirection = &.{},
names: []const NameEntry = &.{},

/// The built-in ones.
pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!Stars {
    return parse(arena, @embedFile("../data/stars.csv"));
}

/// The texts must live as long as the stars.
pub fn parse(arena: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}!Stars {
    var list: std.ArrayList(Star) = .empty;
    var named: std.ArrayList(NameEntry) = .empty;
    var csv: Csv = .init(bytes);
    while (csv.next()) {
        const ra = std.math.degreesToRadians(csv.number("ra_deg") orelse continue);
        const dec = std.math.degreesToRadians(csv.number("dec_deg") orelse continue);
        const star: Star = .{
            .place = vec.scale(vec.direction(ra, dec), csv.number("distance_ly") orelse continue),
            .velocity = .{ csv.number("vx") orelse 0, csv.number("vy") orelse 0, csv.number("vz") orelse 0 },
            .magnitude = csv.number("vmag") orelse continue,
            .spectral = csv.text("spectral"),
            .hr = csv.integer("hr"),
            .hd = csv.integer("hd"),
            .sao = csv.integer("sao"),
            .gc = csv.integer("gc"),
            .flamsteed = csv.integer("flamsteed"),
            .bayer = csv.integer("bayer"),
            .constellation = csv.text("constellation"),
        };
        try list.append(arena, star);
        for (name_columns) |column| {
            var buffer: [32]u8 = undefined;
            var title = column;
            var count: usize = 1;
            // The first empty one ends the list.
            while (csv.text(title).len > 0) {
                try named.append(arena, .{ .name = csv.text(title), .hd = star.hd, .language = column });
                count += 1;
                title = std.mem.print(&buffer, "{s}_{d}", .{ column, count }) catch break;
            }
        }
    }
    return of(arena, list.items, named.items);
}

/// Both must live as long as the stars.
pub fn of(arena: std.mem.Allocator, list: []const Star, names: []const NameEntry) error{OutOfMemory}!Stars {
    const sorted = try arena.alloc(StarDirection, list.len);
    for (sorted, list) |*seen, *star| seen.* = .{ .direction = vec.normalize(star.place) orelse .{ 0, 0, 0 }, .star = star };
    std.mem.sort(StarDirection, sorted, {}, southOf);
    return .{ .list = list, .by_declination = sorted, .names = names };
}

fn southOf(_: void, a: StarDirection, b: StarDirection) bool {
    return a.direction[2] < b.direction[2];
}

const tolerance = star_matching.max_separation;

/// Moves the points of a model that are stars of the object library, from its
/// star fields and constellations, to the places of the stars. What a growing
/// parameter adds to a point stays the same.
pub fn correct(stars: *const Stars, model: *Model) void {
    var found: usize = 0;
    for (model.records) |*record| found += @intFromBool(stars.inLibraryAt(record.point.pos) != null);
    if (found == 0 or found * star_matching.max_points_per_star < model.records.len) return;
    for (model.records) |*record| {
        if (stars.inLibraryAt(record.point.pos)) |star| record.point.pos = star.place;
    }
}

fn inLibraryAt(stars: *const Stars, place: vec.Vec) ?*const Star {
    if (!(vec.length(place) > star_matching.nearest)) return null;
    const way = correctedDirection(vec.normalize(place) orelse return null) orelse return null;
    const first = std.sort.lowerBound(StarDirection, stars.by_declination, way[2] - tolerance, compareNorth);
    var best: ?*const Star = null;
    var nearest_distance: f64 = tolerance;
    for (stars.by_declination[first..]) |seen| {
        if (seen.direction[2] > way[2] + tolerance) break;
        const apart = vec.length(vec.sub(seen.direction, way));
        if (apart > nearest_distance) continue;
        nearest_distance = apart;
        best = seen.star;
    }
    return best;
}

/// The true direction of a star of the object library, whose right ascensions
/// have a tenth of the seconds: 4h 49m 5.03s for 4h 49m 50.3s. Null if it has
/// more seconds than that allows.
fn correctedDirection(way: vec.Vec) ?vec.Vec {
    const per_second = std.math.tau / physical.seconds_per_day;
    const time = @mod(std.math.atan2(way[1], way[0]), std.math.tau) / per_second;
    const minute = 60 * @floor((time + star_matching.rounding) / 60);
    const seconds = time - minute;
    if (seconds > star_matching.max_seconds) return null;
    return vec.direction((minute + 10 * seconds) * per_second, std.math.asin(std.math.clamp(way[2], -1, 1)));
}

fn compareNorth(north: f64, seen: StarDirection) std.math.Order {
    return std.math.order(north, seen.direction[2]);
}

/// Finds a star by its name (`sirius`, `cor caroli`), by a catalog number
/// (`bs 4295`, `bs4295`, `hd 48915`), or by a letter or number in a
/// constellation (`tau cet`, `epsilon eridani`, `61 cyg`). Of several with
/// one letter, it returns the brightest.
pub fn find(stars: *const Stars, words: []const u8) ?*const Star {
    for (stars.names) |it| if (std.ascii.eqlIgnoreCase(it.name, words)) return stars.findByCatalog("hd", it.hd);
    const first, const second = std.mem.cutScalar(u8, words, ' ') orelse glued: {
        // `bs4295`
        const digit = std.mem.findAny(u8, words, "0123456789") orelse return null;
        break :glued .{ words[0..digit], words[digit..] };
    };
    if (std.fmt.parseInt(u32, second, 10)) |number| {
        inline for (.{ .{ "bs", "hr" }, .{ "hr", "hr" }, .{ "hd", "hd" }, .{ "sao", "sao" }, .{ "gc", "gc" } }) |catalog| {
            if (std.ascii.eqlIgnoreCase(first, catalog[0])) return stars.findByCatalog(catalog[1], number);
        }
        return null;
    } else |_| {}
    const flamsteed = std.fmt.parseInt(u32, first, 10) catch 0;
    const bayer: u32 = if (flamsteed > 0) 0 else for (stars_constants.greek, 1..) |letter, i| {
        if (first.len >= 2 and std.ascii.startsWithIgnoreCase(letter, first)) break @intCast(i);
    } else return null;
    var best: ?*const Star = null;
    for (stars.list) |*star| {
        if (if (flamsteed > 0) star.flamsteed != flamsteed else star.bayer != bayer) continue;
        // The whole word is allowed, as `eridani` for ERI.
        if (star.constellation.len == 0 or !std.ascii.startsWithIgnoreCase(second, star.constellation)) continue;
        if (best == null or star.magnitude < best.?.magnitude) best = star;
    }
    return best;
}

fn findByCatalog(stars: *const Stars, comptime catalog: []const u8, number: u32) ?*const Star {
    if (number == 0) return null;
    for (stars.list) |*star| if (@field(star, catalog) == number) return star;
    return null;
}
