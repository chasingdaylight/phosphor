//! The stars: where they are, where they go, how bright they are and what
//! they are called. The built-in ones are read from `../data/stars.csv`, which
//! `tools/star_table.py` makes from the Bright Star Catalogue, the SAO Star
//! Catalog, the Henry Draper Catalogue and Wikidata; `../data/sources.csv` has
//! the sources and their terms:
//!
//! - `ra_deg`, `dec_deg`, `distance_ly`: the place in the year 2000
//! - `vx`, `vy`, `vz`: light years in 1000 years, on the axes of the models
//! - `vmag`, the magnitude
//! - `hr`, `hd`, `sao`, `gc`: the numbers in the catalogs, empty for none
//! - `flamsteed`, `bayer`, `bayer_index`, `constellation`: Flamsteed's
//!   number, Bayer's letter by its number and which of several it is
//!
//! - `angles_from` and the like: the sources, by their marks in
//!   `../data/sources.csv`; the program does not read them
//! - `name`, `chinese`, `japanese`, `korean`: the name to show in each
//!   language; its other names are in `name_2`, `name_3` and so on
//! - `meaning`: of `name`, empty if not known; the program does not read it
const std = @import("std");
const physical = @import("../constants/physical.zig");
const letters = @import("../constants/stars.zig");
const matching = @import("../constants/star_matching.zig").library;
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
    /// Of the constellation, empty if it has neither of the two.
    constellation: []const u8 = "",
};

/// The column of the names that `show ... star english` tells.
pub const english = "name";
/// A name and the column it is from. The first of a star in a column is
/// the one to show.
pub const Named = struct { name: []const u8, hd: u32, language: []const u8 = english };
const name_columns = [_][]const u8{ english, "chinese", "japanese", "korean" };

/// Where a star is seen: a direction of length 1.
const Seen = struct { way: vec.Vec, star: *const Star };

/// In the order of the file.
list: []const Star = &.{},
/// The same, from the southernmost to the northernmost.
by_north: []const Seen = &.{},
names: []const Named = &.{},

/// The built-in ones.
pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!Stars {
    return parse(arena, @embedFile("../data/stars.csv"));
}

/// The texts must stay as long as the stars.
pub fn parse(arena: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}!Stars {
    var list: std.ArrayList(Star) = .empty;
    var named: std.ArrayList(Named) = .empty;
    var csv: Csv = .init(bytes);
    while (csv.next()) {
        const ra = std.math.degreesToRadians(csv.number("ra_deg") orelse continue);
        const dec = std.math.degreesToRadians(csv.number("dec_deg") orelse continue);
        const star: Star = .{
            .place = vec.scale(toward(ra, dec), csv.number("distance_ly") orelse continue),
            .velocity = .{ csv.number("vx") orelse 0, csv.number("vy") orelse 0, csv.number("vz") orelse 0 },
            .magnitude = csv.number("vmag") orelse continue,
            .spectral = csv.text("spectral"),
            .hr = csv.count("hr"),
            .hd = csv.count("hd"),
            .sao = csv.count("sao"),
            .gc = csv.count("gc"),
            .flamsteed = csv.count("flamsteed"),
            .bayer = csv.count("bayer"),
            .constellation = csv.text("constellation"),
        };
        try list.append(arena, star);
        for (name_columns) |column| {
            var buffer: [32]u8 = undefined;
            var title = column;
            var count: usize = 1;
            // The first empty one is the end.
            while (csv.text(title).len > 0) {
                try named.append(arena, .{ .name = csv.text(title), .hd = star.hd, .language = column });
                count += 1;
                title = std.mem.print(&buffer, "{s}_{d}", .{ column, count }) catch break;
            }
        }
    }
    return of(arena, list.items, named.items);
}

/// Both must stay as long as the stars.
pub fn of(arena: std.mem.Allocator, list: []const Star, names: []const Named) error{OutOfMemory}!Stars {
    const sorted = try arena.alloc(Seen, list.len);
    for (sorted, list) |*seen, *star| seen.* = .{ .way = vec.normalize(star.place) orelse .{ 0, 0, 0 }, .star = star };
    std.mem.sort(Seen, sorted, {}, southOf);
    return .{ .list = list, .by_north = sorted, .names = names };
}

/// A direction of length 1, from radians.
pub fn toward(ra: f64, dec: f64) vec.Vec {
    return .{ @cos(dec) * @cos(ra), @cos(dec) * @sin(ra), @sin(dec) };
}

fn southOf(_: void, a: Seen, b: Seen) bool {
    return a.way[2] < b.way[2];
}

const same = matching.same;

/// Moves the points of a model that are stars of the object library, those
/// of its star fields and constellations, to where the stars are. What is
/// added to a point as a parameter grows stays as it is.
pub fn correct(stars: *const Stars, model: *Model) void {
    var found: usize = 0;
    for (model.records) |*record| found += @intFromBool(stars.inLibraryAt(record.point.pos) != null);
    if (found == 0 or found * matching.least_share < model.records.len) return;
    for (model.records) |*record| {
        if (stars.inLibraryAt(record.point.pos)) |star| record.point.pos = star.place;
    }
}

fn inLibraryAt(stars: *const Stars, place: vec.Vec) ?*const Star {
    if (!(vec.length(place) > matching.nearest)) return null;
    const way = mended(vec.normalize(place) orelse return null) orelse return null;
    const first = std.sort.lowerBound(Seen, stars.by_north, way[2] - same, compareNorth);
    var best: ?*const Star = null;
    var least: f64 = same;
    for (stars.by_north[first..]) |seen| {
        if (seen.way[2] > way[2] + same) break;
        const apart = vec.length(vec.sub(seen.way, way));
        if (apart > least) continue;
        least = apart;
        best = seen.star;
    }
    return best;
}

/// The true direction of a star of the object library, whose right
/// ascensions have a tenth of the seconds: 4h 49m 5.03s for 4h 49m 50.3s.
/// Null if it has more seconds than that leaves.
fn mended(way: vec.Vec) ?vec.Vec {
    const per_second = std.math.tau / physical.seconds_per_day;
    const time = @mod(std.math.atan2(way[1], way[0]), std.math.tau) / per_second;
    const minute = 60 * @floor((time + matching.rounding) / 60);
    const seconds = time - minute;
    if (seconds > matching.most_seconds) return null;
    return toward((minute + 10 * seconds) * per_second, std.math.asin(std.math.clamp(way[2], -1, 1)));
}

fn compareNorth(north: f64, seen: Seen) std.math.Order {
    return std.math.order(north, seen.way[2]);
}

/// The star of a name (`sirius`, `cor caroli`), of a number in a
/// catalog (`bs 4295`, `bs4295`, `hd 48915`) or of a letter or number in a
/// constellation (`tau cet`, `epsilon eridani`, `61 cyg`). Of several
/// with one letter, it is the brightest.
pub fn find(stars: *const Stars, words: []const u8) ?*const Star {
    for (stars.names) |it| if (std.ascii.eqlIgnoreCase(it.name, words)) return stars.numbered("hd", it.hd);
    const first, const second = std.mem.cutScalar(u8, words, ' ') orelse glued: {
        // `bs4295`
        const digit = std.mem.findAny(u8, words, "0123456789") orelse return null;
        break :glued .{ words[0..digit], words[digit..] };
    };
    if (std.fmt.parseInt(u32, second, 10)) |number| {
        inline for (.{ .{ "bs", "hr" }, .{ "hr", "hr" }, .{ "hd", "hd" }, .{ "sao", "sao" }, .{ "gc", "gc" } }) |catalog| {
            if (std.ascii.eqlIgnoreCase(first, catalog[0])) return stars.numbered(catalog[1], number);
        }
        return null;
    } else |_| {}
    const flamsteed = std.fmt.parseInt(u32, first, 10) catch 0;
    const bayer: u32 = if (flamsteed > 0) 0 else for (letters.greek, 1..) |letter, i| {
        if (first.len >= 2 and std.ascii.startsWithIgnoreCase(letter, first)) break @intCast(i);
    } else return null;
    var best: ?*const Star = null;
    for (stars.list) |*star| {
        if (if (flamsteed > 0) star.flamsteed != flamsteed else star.bayer != bayer) continue;
        // The whole word may be written, as `eridani` for ERI.
        if (star.constellation.len == 0 or !std.ascii.startsWithIgnoreCase(second, star.constellation)) continue;
        if (best == null or star.magnitude < best.?.magnitude) best = star;
    }
    return best;
}

fn numbered(stars: *const Stars, comptime catalog: []const u8, number: u32) ?*const Star {
    if (number == 0) return null;
    for (stars.list) |*star| if (@field(star, catalog) == number) return star;
    return null;
}
