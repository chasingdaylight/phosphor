//! A cubic Bezier curve, by the distance gone along it.
const std = @import("std");
const vec = @import("../render/vec.zig");

const Bezier = @This();

/// Steps of the Simpson rule for a length; even.
const length_steps = 16;
/// Enough to halve the way to a point down to rounding, if nothing is faster.
const max_tries = 50;
/// How near a distance has to be found, as a part of the length.
const tolerance = 1e-10;

/// Where it starts, two handles, and where it ends.
points: [4]vec.Vec,

pub fn at(curve: Bezier, t: f64) vec.Vec {
    const u = 1 - t;
    return curve.weightedSum(.{ u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t });
}

pub fn length(curve: Bezier) f64 {
    return curve.lengthTo(1);
}

/// The point after `distance` of `total`, its length.
pub fn atDistance(curve: Bezier, distance: f64, total: f64) vec.Vec {
    if (distance <= 0) return curve.points[0];
    if (distance >= total) return curve.points[3];
    var low: f64 = 0;
    var high: f64 = 1;
    var t = distance / total;
    // Newton steps, or halves where they lead astray.
    for (0..max_tries) |_| {
        const off = curve.lengthTo(t) - distance;
        if (@abs(off) < tolerance * total) break;
        if (off > 0) high = t else low = t;
        const next = t - off / curve.speed(t);
        t = if (next > low and next < high) next else (low + high) / 2;
    }
    return curve.at(t);
}

fn speed(curve: Bezier, t: f64) f64 {
    const u = 1 - t;
    return vec.length(curve.weightedSum(.{ -3 * u * u, 3 * u * (u - 2 * t), 3 * t * (2 * u - t), 3 * t * t }));
}

fn lengthTo(curve: Bezier, t: f64) f64 {
    const step = t / length_steps;
    var sum = curve.speed(0) + curve.speed(t);
    for (1..length_steps) |i| {
        const weight: f64 = if (i % 2 == 1) 4 else 2;
        sum += weight * curve.speed(step * @as(f64, @floatFromInt(i)));
    }
    return sum * step / 3;
}

fn weightedSum(curve: Bezier, weights: [4]f64) vec.Vec {
    var sum: vec.Vec = @splat(0);
    for (curve.points, weights) |point, weight| sum = vec.add(sum, vec.scale(point, weight));
    return sum;
}
