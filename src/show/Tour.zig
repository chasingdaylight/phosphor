//! The path of a body through the places of a `tour`: a cubic spline by
//! time, without corners or jerks, as a Digistar II has it as far as is known.
//! Other shapes are kept for comparison; the distances between the places
//! shape them, not the times.
const std = @import("std");
const tour_constants = @import("../constants/tour.zig");
const vec = @import("../render/vec.zig");
const Bezier = @import("Bezier.zig");
const cubic_spline = @import("cubic_spline.zig");

const Tour = @This();

pub const Stop = struct {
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
start_speed: f64,
/// Other numbers are for programs that try other shapes.
tuning: Tuning = .{},

/// `by_time` is the cubic spline of the places by time. `by_distance` is the
/// cubic spline by the distances between the places, with the speed along it
/// a spline by time. `bezier` has the directions of `by_distance` at the
/// stops, with handles of the lengths in `Tuning`.
pub const Shape = enum { by_time, by_distance, bezier };

/// What shapes the path; see `../constants/tour.zig`.
pub const Tuning = struct {
    shape: Shape = .by_time,
    handle: f64 = tour_constants.handle,
    max_handle: f64 = tour_constants.max_handle,
    max_speed: f64 = tour_constants.max_speed,
};

/// How long the two handles at a stop are.
pub const HandleLengths = struct { back: f64, ahead: f64 };

const Piece = cubic_spline.Piece;

/// `moving` is the velocity at that time, per second.
pub fn init(arena: std.mem.Allocator, body: u32, number: u32, time: f64, place: vec.Vec, moving: vec.Vec) error{OutOfMemory}!Tour {
    var tour: Tour = .{ .body = body, .number = number, .heading = vec.normalize(moving), .start_speed = vec.length(moving) };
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
    if (a.length == 0 and tour.tuning.shape != .by_time) return a.place;
    const span = b.time - a.time;
    const t = std.math.clamp((time - a.time) / span, 0, 1);
    if (tour.tuning.shape == .by_time) return between(a, b).at(t);
    const distance = a.length * t * t * (3 - 2 * t) + span * (a.speed * t * (1 - t) * (1 - t) - b.speed * t * t * (1 - t));
    return between(a, b).atDistance(distance, a.length);
}

/// The piece of the path from one stop to the next.
pub fn between(a: Stop, b: Stop) Bezier {
    return .{ .points = .{ a.place, vec.add(a.place, a.ahead), vec.add(b.place, b.back), b.place } };
}

pub fn velocity(tour: *const Tour, time: f64) vec.Vec {
    const step: f64 = 1e-3;
    return vec.scale(vec.sub(tour.at(time + step), tour.at(time)), 1 / step);
}

fn fit(tour: *Tour) void {
    const stops = tour.stops.items;
    if (stops.len < 2) return;
    var total: f64 = 0;
    for (stops[0 .. stops.len - 1], stops[1..]) |*a, b| {
        a.straight = vec.length(vec.sub(b.place, a.place));
        total += a.straight;
    }
    for (stops[0 .. stops.len - 1]) |*a| {
        if (a.straight == 0) a.straight = tour_constants.no_length * total;
        a.length = a.straight;
    }
    if (tour.tuning.shape == .by_time) return tour.fitByTime();
    if (total == 0) return;
    // The slopes of a cubic spline through the stops, by distance.
    cubic_spline.solve(Stop, stops, tour.heading, null, struct {
        fn piece(a: Stop, b: Stop) Piece {
            return .{ .span = a.straight, .slope = vec.scale(vec.sub(b.place, a.place), 1 / a.straight) };
        }
    }.piece);
    tour.setHandles(null);
}

/// The cubic spline of the places by time: it starts at the velocity the body
/// had, and its end is free, so it arrives at speed.
fn fitByTime(tour: *Tour) void {
    const stops = tour.stops.items;
    const moving: vec.Vec = if (tour.heading) |heading| vec.scale(heading, tour.start_speed) else @splat(0);
    cubic_spline.solve(Stop, stops, moving, null, struct {
        fn piece(a: Stop, b: Stop) Piece {
            const span = b.time - a.time;
            return .{ .span = span, .slope = vec.scale(vec.sub(b.place, a.place), 1 / span) };
        }
    }.piece);
    for (stops[0 .. stops.len - 1], stops[1..]) |*a, *b| {
        const third = (b.time - a.time) / 3;
        a.ahead = vec.scale(a.slope, third);
        b.back = vec.scale(b.slope, -third);
        a.length = between(a.*, b.*).length();
    }
}

/// Shapes the path anew: at each stop it goes along `directions`, with handles as
/// long as `reaches` says, or as long as the tour makes them itself. For
/// programs that try other shapes; Phosphor does not call it.
pub fn reshape(tour: *Tour, directions: []const vec.Vec, reaches: ?[]const HandleLengths) void {
    const stops = tour.stops.items;
    if (stops.len < 2 or stops[0].length == 0) return;
    if (tour.tuning.shape == .by_time) tour.tuning.shape = .by_distance;
    for (stops, directions) |*stop, direction| stop.slope = direction;
    tour.setHandles(reaches);
}

/// Sets the handles along the slopes, then the lengths and the speeds.
fn setHandles(tour: *Tour, reaches: ?[]const HandleLengths) void {
    const stops = tour.stops.items;
    const end = stops.len - 1;
    const spline = reaches == null and tour.tuning.shape == .by_distance;
    for (stops, 0..) |*stop, i| {
        const direction = vec.normalize(stop.slope) orelse @as(vec.Vec, @splat(0));
        const before = if (i > 0) stops[i - 1].straight else std.math.inf(f64);
        const after = if (i < end) stop.straight else std.math.inf(f64);
        const it: HandleLengths = if (reaches) |all|
            all[i]
        else if (spline)
            .{ .back = splineHandle(stop.slope, before), .ahead = splineHandle(stop.slope, after) }
        else
            .{ .back = tour.handleLength(before, after), .ahead = tour.handleLength(after, before) };
        stop.back = vec.scale(direction, -it.back);
        stop.ahead = vec.scale(direction, it.ahead);
    }
    if (!spline) tour.aimFreeEnds();
    for (stops[0..end], stops[1..]) |*piece, next| piece.length = @max(piece.straight, between(piece.*, next).length());
    tour.setSpeeds();
}

/// The handle that makes a Bezier curve the piece of the cubic spline.
fn splineHandle(slope: vec.Vec, length: f64) f64 {
    return if (std.math.isInf(length)) 0 else vec.length(slope) * length / 3;
}

/// A free end points at the handle nearest to it.
fn aimFreeEnds(tour: *Tour) void {
    const stops = tour.stops.items;
    const end = stops.len - 1;
    const first, const second = .{ &stops[0], stops[1] };
    if (tour.heading == null) {
        const goal = if (end > 1) vec.add(second.place, second.back) else second.place;
        first.ahead = vec.scale(vec.normalize(vec.sub(goal, first.place)) orelse @as(vec.Vec, @splat(0)), tour.handleLength(first.straight, std.math.inf(f64)));
    }
    const a, const b = .{ stops[end - 1], &stops[end] };
    const from = vec.add(a.place, a.ahead);
    b.back = vec.scale(vec.normalize(vec.sub(from, b.place)) orelse @as(vec.Vec, @splat(0)), tour.handleLength(a.straight, std.math.inf(f64)));
}

/// Length of the handle of a piece at a stop, with `other` on its far side.
fn handleLength(tour: *const Tour, length: f64, other: f64) f64 {
    return if (std.math.isInf(length)) 0 else @min(tour.tuning.handle * length, tour.tuning.max_handle * other);
}

/// Sets the speeds: the distance gone is a cubic spline by time, without
/// jerks. It starts at the speed it had, and it does not slow down to rest
/// at the last place, as a Digistar II has it.
fn setSpeeds(tour: *Tour) void {
    const stops = tour.stops.items;
    const mean = struct {
        fn of(a: Stop, b: Stop) f64 {
            return a.length / (b.time - a.time);
        }
    }.of;
    stops[0].speed = @min(tour.start_speed, tour.tuning.max_speed * mean(stops[0], stops[1]));
    const end = stops.len - 1;
    cubic_spline.solve(Stop, stops, .{ stops[0].speed, 0, 0 }, null, struct {
        fn piece(a: Stop, b: Stop) Piece {
            return .{ .span = b.time - a.time, .slope = .{ mean(a, b), 0, 0 } };
        }
    }.piece);
    stops[end].speed = std.math.clamp(stops[end].slope[0], 0, tour.tuning.max_speed * mean(stops[end - 1], stops[end]));
    for (1..stops.len - 1) |i| {
        const slower_mean = @min(mean(stops[i - 1], stops[i]), mean(stops[i], stops[i + 1]));
        stops[i].speed = std.math.clamp(stops[i].slope[0], 0, tour.tuning.max_speed * slower_mean);
    }
}
