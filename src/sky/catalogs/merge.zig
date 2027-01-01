//! Gives the stars the values of a downloaded catalog. The set of stars,
//! their numbers, and their names stay the same: shows count on them. A star
//! or a value missing in the catalog also stays.
const std = @import("std");
const physical = @import("../../constants/physical.zig");
const star_matching = @import("../../constants/star_matching.zig").catalog;
const vec = @import("../../render/vec.zig");
const Stars = @import("../Stars.zig");
const Entry = @import("Entry.zig");

const Star = Stars.Star;

pub const Merged = struct { stars: Stars, matched: usize };

const millennium = 1000.0;

const Index = struct {
    entries: []const Entry,
    by_hr: std.AutoHashMapUnmanaged(u32, u32) = .empty,
    by_hd: std.AutoHashMapUnmanaged(u32, u32) = .empty,
    /// Entry numbers, from south to north.
    by_dec: []u32 = &.{},

    fn init(arena: std.mem.Allocator, entries: []const Entry) error{OutOfMemory}!Index {
        var index: Index = .{ .entries = entries, .by_dec = try arena.alloc(u32, entries.len) };
        for (entries, index.by_dec, 0..) |entry, *slot, i| {
            slot.* = @intCast(i);
            if (entry.hr > 0) try index.putBrighter(arena, &index.by_hr, entry.hr, @intCast(i));
            if (entry.hd > 0) try index.putBrighter(arena, &index.by_hd, entry.hd, @intCast(i));
        }
        std.mem.sort(u32, index.by_dec, entries, southOf);
        return index;
    }

    /// Keeps the brighter part of a double star with one number.
    fn putBrighter(index: *Index, arena: std.mem.Allocator, map: *std.AutoHashMapUnmanaged(u32, u32), number: u32, i: u32) error{OutOfMemory}!void {
        const slot = try map.getOrPut(arena, number);
        if (!slot.found_existing or magnitudeOrInfinity(index.entries[i]) < magnitudeOrInfinity(index.entries[slot.value_ptr.*])) slot.value_ptr.* = i;
    }

    fn southOf(entries: []const Entry, a: u32, b: u32) bool {
        return entries[a].dec < entries[b].dec;
    }

    fn order(index: *const Index, dec: f64, i: u32) std.math.Order {
        return std.math.order(dec, index.entries[i].dec);
    }

    fn find(index: *const Index, star: *const Star, way: vec.Vec) ?*const Entry {
        for ([_]?u32{ index.by_hr.get(star.hr), index.by_hd.get(star.hd) }) |found| {
            const entry = &index.entries[found orelse continue];
            if (directionDistance(entry, way) < star_matching.max_separation_numbered) return entry;
        }
        const dec = std.math.asin(std.math.clamp(way[2], -1, 1));
        const Search = struct { index: *const Index, dec: f64 };
        const first = std.sort.lowerBound(u32, index.by_dec, Search{ .index = index, .dec = dec - star_matching.max_separation }, struct {
            fn compare(it: Search, i: u32) std.math.Order {
                return it.index.order(it.dec, i);
            }
        }.compare);
        var best: ?*const Entry = null;
        var best_cost = std.math.inf(f64);
        for (index.by_dec[first..]) |i| {
            const entry = &index.entries[i];
            if (entry.dec > dec + star_matching.max_separation) break;
            const distance = directionDistance(entry, way);
            const magnitude_difference = @abs((entry.magnitude orelse continue) - star.magnitude);
            if (distance > star_matching.max_separation or magnitude_difference > star_matching.max_magnitude_difference) continue;
            const cost = distance / star_matching.per_magnitude + magnitude_difference;
            if (cost >= best_cost) continue;
            best_cost = cost;
            best = entry;
        }
        return best;
    }
};

fn magnitudeOrInfinity(entry: Entry) f64 {
    return entry.magnitude orelse std.math.inf(f64);
}

fn directionDistance(entry: *const Entry, way: vec.Vec) f64 {
    return vec.length(vec.sub(vec.direction(entry.ra, entry.dec), way));
}

pub fn merge(arena: std.mem.Allocator, stars: *const Stars, entries: []const Entry) error{OutOfMemory}!Merged {
    const index: Index = try .init(arena, entries);
    const list = try arena.dupe(Star, stars.list);
    var matched: usize = 0;
    for (list) |*star| {
        const entry = index.find(star, vec.normalize(star.place) orelse continue) orelse continue;
        matched += 1;
        try applyEntry(arena, star, entry);
    }
    return .{ .stars = try .of(arena, list, stars.names), .matched = matched };
}

fn applyEntry(arena: std.mem.Allocator, star: *Star, entry: *const Entry) error{OutOfMemory}!void {
    const old_distance = vec.length(star.place);
    const distance = entry.distance orelse old_distance;
    const way = vec.direction(entry.ra, entry.dec);
    star.place = vec.scale(way, distance);
    if (entry.motion) |motion| {
        const east: vec.Vec = .{ -@sin(entry.ra), @cos(entry.ra), 0 };
        const north: vec.Vec = .{ -@sin(entry.dec) * @cos(entry.ra), -@sin(entry.dec) * @sin(entry.ra), @cos(entry.dec) };
        const tangential = vec.add(vec.scale(east, motion[0]), vec.scale(north, motion[1]));
        star.velocity = vec.add(vec.scale(tangential, distance * millennium), vec.scale(way, (entry.radial_velocity orelse 0) * physical.light_years_per_km_s));
    } else star.velocity = vec.scale(star.velocity, distance / old_distance);
    if (entry.magnitude) |magnitude| star.magnitude = magnitude;
    // The entries are freed when the stars are made.
    if (entry.spectral.len > 0) star.spectral = try arena.dupe(u8, entry.spectral);
}
