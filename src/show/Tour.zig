//! The path of a body through the places of a `tour`: a Bezier curve without
//! corners, shaped by the distances between the places, not their times, so
//! that it is the same at any speed. That the Digistar did this is a guess;
//! of the curves tried, it is best at keeping riders above the rails of a
//! roller coaster and inside tunnels.
const std = @import("std");
const tuning = @import("../constants/tour.zig");
const vec = @import("../render/vec.zig");
const Bezier = @import("Bezier.zig");

const Tour = @This();

const Stop = struct {
    time: f64,
    place: vec.Vec,
    /// Straight distance to the next stop, and the distance along the path.
    straight: f64 = 0,
    length: f64 = 0,
    /// Along the path, per second.
    speed: f64 = 0,
    /// From the place to the handle before it, and to the one after it.
    back: vec.Vec = @splat(0),
    ahead: vec.Vec = @splat(0),
    /// Used only while fitting the path: what `solve` finds.
    slope: vec.Vec = @splat(0),
    share: f64 = 0,
};

body: u32,
/// The number of its `tour begin`.
number: u32,
/// The first is where the body was.
stops: std.ArrayList(Stop) = .empty,
/// The direction it was already moving in, if any.
heading: ?vec.Vec,
/// The speed it had.
before: f64,

/// `moving` is the velocity at that time, per second.
pub fn init(arena: std.mem.Allocator, body: u32, number: u32, time: f64, place: vec.Vec, moving: vec.Vec) error{OutOfMemory}!Tour {
    var tour: Tour = .{ .body = body, .number = number, .heading = vec.normalize(moving), .before = vec.length(moving) };
    try tour.stops.append(arena, .{ .time = time, .place = place });
    return tour;
}

pub fn last(tour: *const Tour) Stop {
    return tour.stops.items[tour.stops.items.len - 1];
}

/// Adds a place to reach by `time`. If that is not later than the last stop,
/// it replaces the place of that stop.
pub fn add(tour: *Tour, arena: std.mem.Allocator, time: f64, place: vec.Vec) error{OutOfMemory}!void {
    if (time > tour.last().time) {
        try tour.stops.append(arena, .{ .time = time, .place = place });
    } else tour.stops.items[tour.stops.items.len - 1].place = place;
    tour.fit();
}

/// Moves the whole path.
pub fn shift(tour: *Tour, by: vec.Vec) void {
    for (tour.stops.items) |*stop| stop.place = vec.add(stop.place, by);
}

pub fn at(tour: *const Tour, time: f64) vec.Vec {
    const stops = tour.stops.items;
    if (time >= tour.last().time) return tour.last().place;
    var i: usize = 0;
    while (stops[i + 1].time <= time) i += 1;
    const a, const b = .{ stops[i], stops[i + 1] };
    if (a.length == 0) return a.place;
    const span = b.time - a.time;
    const t = std.math.clamp((time - a.time) / span, 0, 1);
    const gone = a.length * t * t * (3 - 2 * t) + span * (a.speed * t * (1 - t) * (1 - t) - b.speed * t * t * (1 - t));
    return between(a, b).after(gone, a.length);
}

fn between(a: Stop, b: Stop) Bezier {
    return .{ .points = .{ a.place, vec.add(a.place, a.ahead), vec.add(b.place, b.back), b.place } };
}

pub fn velocity(tour: *const Tour, time: f64) vec.Vec {
    const step: f64 = 1e-3;
    return vec.scale(vec.sub(tour.at(time + step), tour.at(time)), 1 / step);
}

fn fit(tour: *Tour) void {
    const stops = tour.stops.items;
    if (stops.len < 2) return;
    var whole: f64 = 0;
    for (stops[0 .. stops.len - 1], stops[1..]) |*a, b| {
        a.straight = vec.length(vec.sub(b.place, a.place));
        whole += a.straight;
    }
    for (stops[0 .. stops.len - 1]) |*a| {
        if (a.straight == 0) a.straight = tuning.no_length * whole;
        a.length = a.straight;
    }
    if (whole == 0) return;
    tour.bend();
    for (stops[0 .. stops.len - 1], stops[1..]) |*a, b| a.length = @max(a.straight, between(a.*, b).length());
    tour.pace();
}

/// Sets the handles. They point as a cubic spline through the stops does.
fn bend(tour: *Tour) void {
    const stops = tour.stops.items;
    const end = stops.len - 1;
    solve(stops, tour.heading, null, struct {
        fn piece(a: Stop, b: Stop) Piece {
            return .{ .span = a.straight, .slope = vec.scale(vec.sub(b.place, a.place), 1 / a.straight) };
        }
    }.piece);
    for (stops, 0..) |*stop, i| {
        const way = vec.normalize(stop.slope) orelse @as(vec.Vec, @splat(0));
        const before = if (i > 0) stops[i - 1].straight else std.math.inf(f64);
        const after = if (i < end) stop.straight else std.math.inf(f64);
        stop.back = vec.scale(way, -reach(before, after));
        stop.ahead = vec.scale(way, reach(after, before));
    }
    // A free end points at the handle nearest to it.
    const first, const second = .{ &stops[0], stops[1] };
    if (tour.heading == null) {
        const goal = if (end > 1) vec.add(second.place, second.back) else second.place;
        first.ahead = vec.scale(vec.normalize(vec.sub(goal, first.place)) orelse @as(vec.Vec, @splat(0)), reach(first.straight, std.math.inf(f64)));
    }
    const a, const b = .{ stops[end - 1], &stops[end] };
    const from = vec.add(a.place, a.ahead);
    b.back = vec.scale(vec.normalize(vec.sub(from, b.place)) orelse @as(vec.Vec, @splat(0)), reach(a.straight, std.math.inf(f64)));
}

/// Length of the handle of a piece at a stop, with `other` on its far side.
fn reach(length: f64, other: f64) f64 {
    return if (std.math.isInf(length)) 0 else @min(tuning.handle * length, tuning.most_handle * other);
}

/// Sets the speeds: the distance gone is a cubic spline by time, without
/// jerks. It starts at the speed it had, and comes to rest.
fn pace(tour: *Tour) void {
    const stops = tour.stops.items;
    const mean = struct {
        fn of(a: Stop, b: Stop) f64 {
            return a.length / (b.time - a.time);
        }
    }.of;
    stops[0].speed = @min(tour.before, tuning.most_speed * mean(stops[0], stops[1]));
    solve(stops, .{ stops[0].speed, 0, 0 }, @splat(0), struct {
        fn piece(a: Stop, b: Stop) Piece {
            return .{ .span = b.time - a.time, .slope = .{ mean(a, b), 0, 0 } };
        }
    }.piece);
    stops[stops.len - 1].speed = 0;
    for (1..stops.len - 1) |i| {
        const least = @min(mean(stops[i - 1], stops[i]), mean(stops[i], stops[i + 1]));
        stops[i].speed = std.math.clamp(stops[i].slope[0], 0, tuning.most_speed * least);
    }
}

/// One piece of a spline: how long it is, and how fast it rises on average.
const Piece = struct { span: f64, slope: vec.Vec };

/// Finds the slopes at the stops of the cubic spline with these pieces. An
/// end without a slope is straight.
fn solve(stops: []Stop, start: ?vec.Vec, finish: ?vec.Vec, comptime piece: fn (Stop, Stop) Piece) void {
    const end = stops.len - 1;
    stops[0].share = if (start == null) 0.5 else 0;
    stops[0].slope = start orelse vec.scale(piece(stops[0], stops[1]).slope, 1.5);
    for (1..end) |i| {
        const old, const new = .{ piece(stops[i - 1], stops[i]), piece(stops[i], stops[i + 1]) };
        const pivot = 2 * (old.span + new.span) - new.span * stops[i - 1].share;
        const sum = vec.scale(vec.add(vec.scale(old.slope, new.span), vec.scale(new.slope, old.span)), 3);
        stops[i].share = old.span / pivot;
        stops[i].slope = vec.scale(vec.sub(sum, vec.scale(stops[i - 1].slope, new.span)), 1 / pivot);
    }
    stops[end].slope = finish orelse blk: {
        const last_slope = piece(stops[end - 1], stops[end]).slope;
        break :blk vec.scale(vec.sub(vec.scale(last_slope, 3), stops[end - 1].slope), 1 / (2 - stops[end - 1].share));
    };
    var i = end;
    while (i > 0) {
        i -= 1;
        stops[i].slope = vec.sub(stops[i].slope, vec.scale(stops[i + 1].slope, stops[i].share));
    }
}
