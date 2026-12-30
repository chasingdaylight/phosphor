//! A place on an ellipse, by Kepler's equation as in any textbook, such as
//! Meeus, "Astronomical Algorithms", chapter 30.
const std = @import("std");
const Ellipse = @import("Ellipse.zig");
const vec = @import("../render/vec.zig");

/// Angles in radians. `periapsis` is the longitude of the periapsis,
/// `anomaly` the mean anomaly.
pub const Elements = struct { a: f64, e: f64, i: f64, node: f64, periapsis: f64, anomaly: f64 };

pub fn ellipse(it: Elements) Ellipse {
    const eccentric = eccentricAnomaly(it.anomaly, it.e);
    const semi_minor = it.a * @sqrt(1 - it.e * it.e);
    return .{
        .center = inPlane(it, -it.a * it.e, 0),
        .to_body = inPlane(it, it.a * @cos(eccentric), semi_minor * @sin(eccentric)),
        .conjugate = inPlane(it, -it.a * @sin(eccentric), semi_minor * @cos(eccentric)),
    };
}

/// `x` toward the periapsis, `y` a quarter turn ahead.
fn inPlane(it: Elements, x: f64, y: f64) vec.Vec {
    const argument = it.periapsis - it.node;
    const along = x * @cos(argument) - y * @sin(argument);
    const across = x * @sin(argument) + y * @cos(argument);
    return .{
        along * @cos(it.node) - across * @cos(it.i) * @sin(it.node),
        along * @sin(it.node) + across * @cos(it.i) * @cos(it.node),
        across * @sin(it.i),
    };
}

/// The eccentric anomaly, by bisection and then Newton's method, which
/// alone may run away on a long ellipse.
fn eccentricAnomaly(anomaly: f64, e: f64) f64 {
    const mean = @mod(anomaly + std.math.pi, std.math.tau) - std.math.pi;
    var low: f64 = -std.math.pi;
    var high: f64 = std.math.pi;
    for (0..12) |_| {
        const middle = (low + high) / 2;
        if (middle - e * @sin(middle) < mean) low = middle else high = middle;
    }
    var found = (low + high) / 2;
    for (0..4) |_| found -= (found - e * @sin(found) - mean) / (1 - e * @cos(found));
    return found;
}
