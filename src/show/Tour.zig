//! The path of a body through the places of a `tour`: a curve without
//! corners, shaped by the distances between the places, not their times, so
//! that it is the same at any speed. That the Digistar did this is a guess;
//! of the curves tried, only this one keeps a rider on the roller coaster of
//! a show above its rails.
const std = @import("std");
const vec = @import("../render/vec.zig");

const Tour = @This();

const Stop = struct {
    time: f64,
    place: vec.Vec,
    /// Straight distance to the next stop.
    length: f64 = 0,
    /// Along the path, per second.
    speed: f64 = 0,
    /// Second derivative of the curve by its length.
    bend: vec.Vec = @splat(0),
    /// Used only while solving for the bends.
    share: f64 = 0,
};

/// Limit of a speed relative to the mean speeds around it, so that nothing
/// moves backward.
const most_speed = 3;
/// Length between two stops at the same place, as a part of the whole.
const no_length = 1e-9;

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
    // The part of the length covered so far.
    const u = t * t * (3 - 2 * t) + span / a.length * (a.speed * t * (1 - t) * (1 - t) - b.speed * t * t * (1 - t));
    const v = 1 - u;
    const scale = a.length * a.length / 6;
    var place: vec.Vec = undefined;
    for (&place, a.place, b.place, a.bend, b.bend) |*part, p, q, m, n| {
        part.* = v * p + u * q + scale * ((v * v * v - v) * m + (u * u * u - u) * n);
    }
    return place;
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
        a.length = vec.length(vec.sub(b.place, a.place));
        whole += a.length;
    }
    for (stops[0 .. stops.len - 1]) |*a| {
        if (a.length == 0) a.length = no_length * whole;
    }
    if (whole == 0) return;
    tour.bendAll();
    const mean = struct {
        fn of(a: Stop, b: Stop) f64 {
            return a.length / (b.time - a.time);
        }
    }.of;
    // Starts at the speed it had, and comes to rest.
    stops[0].speed = @min(tour.before, most_speed * mean(stops[0], stops[1]));
    stops[stops.len - 1].speed = 0;
    for (1..stops.len - 1) |i| {
        const old, const new = .{ mean(stops[i - 1], stops[i]), mean(stops[i], stops[i + 1]) };
        const part = (stops[i].time - stops[i - 1].time) / (stops[i + 1].time - stops[i - 1].time);
        stops[i].speed = @min(std.math.lerp(old, new, part), most_speed * @min(old, new));
    }
}

/// The cubic spline through the stops: straight at the end, and at the start
/// unless there is a heading.
fn bendAll(tour: *Tour) void {
    const stops = tour.stops.items;
    const slope = struct {
        fn of(a: Stop, b: Stop) vec.Vec {
            return vec.scale(vec.sub(b.place, a.place), 1 / a.length);
        }
    }.of;
    stops[0].share = 0;
    stops[0].bend = @splat(0);
    if (tour.heading) |way| {
        stops[0].share = 0.5;
        stops[0].bend = vec.scale(vec.sub(slope(stops[0], stops[1]), way), 3 / stops[0].length);
    }
    for (1..stops.len - 1) |i| {
        const before, const here = .{ stops[i - 1], &stops[i] };
        const pivot = 2 * (before.length + here.length) - before.length * before.share;
        const turn = vec.scale(vec.sub(slope(here.*, stops[i + 1]), slope(before, here.*)), 6);
        here.share = here.length / pivot;
        here.bend = vec.scale(vec.sub(turn, vec.scale(before.bend, before.length)), 1 / pivot);
    }
    stops[stops.len - 1].bend = @splat(0);
    var i = stops.len - 1;
    while (i > 0) {
        i -= 1;
        stops[i].bend = vec.sub(stops[i].bend, vec.scale(stops[i + 1].bend, stops[i].share));
    }
}
