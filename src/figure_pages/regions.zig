//! The regions of the constellations, and the stars to label in them.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const BorderReader = @import("../objects/boundaries.zig").BorderReader;
const vec = @import("../render/vec.zig");
const StarTable = @import("StarTable.zig");

const Star = StarTable.Star;

/// Right ascension and declination, in degrees.
pub const Point = [2]f64;
/// A constellation and its borders, as closed lines whose last point is not
/// the first again.
pub const Region = struct { name: []const u8, rings: []const []const Point };
/// The stars to label in a region or an asterism, the brightest first.
pub const Labeled = struct { name: []const u8, stars: []const *const Star };
/// An asterism and the stars of its figure, by HR number.
pub const Group = struct { name: []const u8, stars: []const u32 };

pub const Error = error{ OutOfMemory, BadBorderPoint, OpenBorder };

/// The built-in borders.
pub fn builtIn(arena: std.mem.Allocator) Error![]const Region {
    var reader: BorderReader = .init;
    return rings(arena, &reader);
}

/// The borders of each constellation, joined from the pieces of the file.
pub fn rings(arena: std.mem.Allocator, reader: *BorderReader) Error![]const Region {
    var pieces: std.array_hash_map.String(std.ArrayList([]const Point)) = .empty;
    while (reader.next()) |border| {
        var points: std.ArrayList(Point) = .empty;
        var texts = border.points;
        while (texts.next()) |text| {
            const ra, const dec = std.mem.cutScalar(u8, text, ' ') orelse return error.BadBorderPoint;
            try points.append(arena, .{
                std.fmt.parseFloat(f64, ra) catch return error.BadBorderPoint,
                std.fmt.parseFloat(f64, dec) catch return error.BadBorderPoint,
            });
        }
        if (points.items.len == 0) return error.BadBorderPoint;
        for (border.between) |name| {
            const entry = try pieces.getOrPutValue(arena, name, .empty);
            try entry.value_ptr.append(arena, points.items);
        }
    }
    const found = try arena.alloc(Region, pieces.count());
    for (found, pieces.keys(), pieces.values()) |*region, name, *remaining| {
        var closed: std.ArrayList([]const Point) = .empty;
        while (remaining.pop()) |first| {
            var ring: std.ArrayList(Point) = .empty;
            try ring.appendSlice(arena, first);
            while (!samePoint(ring.items[0], ring.items[ring.items.len - 1])) {
                const end = ring.items[ring.items.len - 1];
                const next = for (remaining.items, 0..) |piece, i| {
                    if (samePoint(end, piece[0]) or samePoint(end, piece[piece.len - 1])) break i;
                } else return error.OpenBorder;
                const piece = remaining.orderedRemove(next);
                if (samePoint(end, piece[0])) {
                    try ring.appendSlice(arena, piece[1..]);
                } else {
                    var at = piece.len - 1;
                    while (at > 0) : (at -= 1) try ring.append(arena, piece[at - 1]);
                }
            }
            try closed.append(arena, ring.items[0 .. ring.items.len - 1]);
        }
        region.* = .{ .name = name, .rings = closed.items };
    }
    return found;
}

fn samePoint(a: Point, b: Point) bool {
    return a[0] == b[0] and a[1] == b[1];
}

fn direction(ra: f64, dec: f64) vec.Vec {
    return vec.direction(std.math.degreesToRadians(ra), std.math.degreesToRadians(dec));
}

/// The constellation that each star is in, by HR number: the one whose
/// border goes once around it.
fn constellationsOfStars(arena: std.mem.Allocator, stars: *const StarTable, regions: []const Region) error{OutOfMemory}!std.array_hash_map.Auto(u32, []const u8) {
    const StarFrame = struct { place: vec.Vec, east: vec.Vec, north: vec.Vec };
    const star_frames = try arena.alloc(StarFrame, stars.all.len);
    for (star_frames, stars.all) |*it, star| {
        const ra = std.math.degreesToRadians(star.ra);
        const dec = std.math.degreesToRadians(star.dec);
        it.* = .{
            .place = vec.direction(ra, dec),
            .east = .{ -@sin(ra), @cos(ra), 0 },
            .north = .{ -@sin(dec) * @cos(ra), -@sin(dec) * @sin(ra), @cos(dec) },
        };
    }
    var found: std.array_hash_map.Auto(u32, []const u8) = .empty;
    var corners: std.ArrayList(vec.Vec) = .empty;
    for (regions) |region| {
        for (region.rings) |ring| {
            corners.clearRetainingCapacity();
            for (ring) |point| try corners.append(arena, direction(point[0], point[1]));
            const bounding_cap = capOf(corners.items);
            for (star_frames, stars.all) |it, star| {
                if (bounding_cap) |cap| {
                    // Neither in the cap nor opposite to it.
                    if (@abs(vec.dot(it.place, cap.middle)) < cap.cosine) continue;
                }
                if (inside(it.place, it.east, it.north, corners.items)) try found.put(arena, star.hr, region.name);
            }
        }
    }
    return found;
}

/// A part of the sky less than half of it, around `middle`.
const Cap = struct { middle: vec.Vec, cosine: f64 };

/// A cap with all corners: the corners do not go around a star that is
/// neither in it nor in the cap opposite to it. Null if the corners are too
/// far apart for one.
fn capOf(corners: []const vec.Vec) ?Cap {
    var sum: vec.Vec = .{ 0, 0, 0 };
    for (corners) |corner| sum = vec.add(sum, corner);
    const middle = vec.normalize(sum) orelse return null;
    var min_cosine: f64 = 1;
    for (corners) |corner| min_cosine = @min(min_cosine, vec.dot(middle, corner));
    return if (min_cosine > figure_pages_constants.cap_margin) .{ .middle = middle, .cosine = min_cosine - figure_pages_constants.cap_margin } else null;
}

fn inside(place: vec.Vec, east: vec.Vec, north: vec.Vec, corners: []const vec.Vec) bool {
    if (corners.len == 0) return false;
    for (corners) |corner| {
        if (!(vec.dot(place, corner) > figure_pages_constants.least_cosine)) return false;
    }
    var winding_angle: f64 = 0;
    var last = bearing(east, north, corners[corners.len - 1]);
    for (corners) |corner| {
        const next = bearing(east, north, corner);
        winding_angle += @mod(next - last + std.math.pi, std.math.tau) - std.math.pi;
        last = next;
    }
    return @abs(winding_angle) > std.math.pi;
}

fn bearing(east: vec.Vec, north: vec.Vec, corner: vec.Vec) f64 {
    return std.math.atan2(vec.dot(east, corner), vec.dot(north, corner));
}

/// Of each region and each group the stars to label.
pub fn labels(arena: std.mem.Allocator, stars: *const StarTable, regions: []const Region, groups: []const Group) error{OutOfMemory}![]const Labeled {
    var by_region: std.array_hash_map.String(std.ArrayList(*const Star)) = .empty;
    const star_constellations = try constellationsOfStars(arena, stars, regions);
    for (star_constellations.keys(), star_constellations.values()) |hr, name| {
        const entry = try by_region.getOrPutValue(arena, name, .empty);
        try entry.value_ptr.append(arena, stars.by_hr.get(hr).?);
    }
    for (groups) |group| {
        const entry = try by_region.getOrPut(arena, group.name);
        entry.value_ptr.* = .empty;
        for (group.stars) |hr| try entry.value_ptr.append(arena, stars.by_hr.get(hr).?);
    }
    const found = try arena.alloc(Labeled, by_region.count());
    for (found, by_region.keys(), by_region.values()) |*labeled, name, region_stars| {
        std.mem.sort(*const Star, region_stars.items, {}, brighter);
        var chosen: std.ArrayList(*const Star) = .empty;
        for (region_stars.items) |star| {
            if (chosen.items.len >= figure_pages_constants.least_labels and star.mag > figure_pages_constants.faintest) break;
            var nearby = stars.within(star.ra, star.dec, figure_pages_constants.close);
            const crowded = while (nearby.next()) |it| {
                if (std.mem.findScalar(*const Star, chosen.items, it.star) != null) break true;
            } else false;
            if (!crowded) try chosen.append(arena, star);
        }
        labeled.* = .{ .name = name, .stars = chosen.items };
    }
    return found;
}

fn brighter(_: void, a: *const Star, b: *const Star) bool {
    return if (a.mag != b.mag) a.mag < b.mag else a.hr < b.hr;
}

/// The letter with its index, the Flamsteed number, or the HR number.
pub fn designation(arena: std.mem.Allocator, star: *const Star) error{OutOfMemory}![2][]const u8 {
    if (star.bayer >= 1 and star.bayer <= figure_pages_constants.letters.len) return .{ figure_pages_constants.letters[star.bayer - 1], star.bayer_index };
    if (star.flamsteed.len > 0) return .{ star.flamsteed, "" };
    return .{ try arena.print("HR {d}", .{star.hr}), "" };
}
