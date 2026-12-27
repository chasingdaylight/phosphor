//! The way of a body through the places of a `tour`: a curve without corners,
//! drawn by the distances between the places and not by their times, so that
//! it goes the same way at any speed. That the Digistar did it so is a guess;
//! of the curves tried, only this one keeps a rider on a show's roller coaster
//! above its rails.
const std = @import("std");
const vec = @import("../render/vec.zig");

const Tour = @This();

const Stop = struct {
    time: f64,
    place: vec.Vec,
    /// To the next one, in a straight line.
    length: f64 = 0,
    /// Along the way, a second.
    speed: f64 = 0,
    /// The curve's second derivative by its length.
    bend: vec.Vec = @splat(0),
    /// While the bends are looked for.
    share: f64 = 0,
};

/// The most that a speed may be of the mean ones around it, so that nothing
/// goes back on its way.
const most_speed = 3;
/// What counts as the length between two stops at one place, as a part of the
/// whole.
const no_length = 1e-9;

body: u32,
/// Which `tour begin` it is of.
number: u32,
/// The first is where the body was.
stops: std.ArrayList(Stop) = .empty,
/// Where it was going, if it was.
heading: ?vec.Vec,
/// How fast.
before: f64,

/// `moving` is how it goes at that time, a second.
pub fn init(arena: std.mem.Allocator, body: u32, number: u32, time: f64, place: vec.Vec, moving: vec.Vec) error{OutOfMemory}!Tour {
    var tour: Tour = .{ .body = body, .number = number, .heading = vec.normalize(moving), .before = vec.length(moving) };
    try tour.stops.append(arena, .{ .time = time, .place = place });
    return tour;
}

pub fn last(tour: *const Tour) Stop {
    return tour.stops.items[tour.stops.items.len - 1];
}

/// Goes on to a place by `time`. One that is not later than the stop before
/// takes its place.
pub fn add(tour: *Tour, arena: std.mem.Allocator, time: f64, place: vec.Vec) error{OutOfMemory}!void {
    if (time > tour.last().time) {
        try tour.stops.append(arena, .{ .time = time, .place = place });
    } else tour.stops.items[tour.stops.items.len - 1].place = place;
    tour.fit();
}

/// Moves the whole way.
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
    // How much of the length is behind.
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
    // It sets off as it was going, and comes to rest.
    stops[0].speed = @min(tour.before, most_speed * mean(stops[0], stops[1]));
    stops[stops.len - 1].speed = 0;
    for (1..stops.len - 1) |i| {
        const old, const new = .{ mean(stops[i - 1], stops[i]), mean(stops[i], stops[i + 1]) };
        const part = (stops[i].time - stops[i - 1].time) / (stops[i + 1].time - stops[i - 1].time);
        stops[i].speed = @min(std.math.lerp(old, new, part), most_speed * @min(old, new));
    }
}

/// The cubic spline through the stops: straight where it ends, and where it
/// begins unless there is a heading.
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
