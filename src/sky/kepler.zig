//! A place on an ellipse, by Kepler's equation as in any textbook, such as
//! Meeus, "Astronomical Algorithms", chapter 30.
const std = @import("std");
const Ellipse = @import("Ellipse.zig");
const vec = @import("../render/vec.zig");

/// Angles in radians: `lan` is the longitude of the ascending node, `lop` the
/// longitude of the periapsis, and `M` the mean anomaly.
pub const Elements = struct {
    a: f64,
    e: f64,
    i: f64,
    lan: f64,
    lop: f64,
    M: f64,
};

pub fn ellipse(it: Elements) Ellipse {
    const E = eccAnom(it.M, it.e);
    const b = it.a * @sqrt(1 - it.e * it.e);
    return .{
        .center = ephFrameToElementsFrame(it, -it.a * it.e, 0),
        .to_body = ephFrameToElementsFrame(it, it.a * @cos(E), b * @sin(E)),
        .conjugate = ephFrameToElementsFrame(it, -it.a * @sin(E), b * @cos(E)),
    };
}

/// From the EPH frame of the orbit to the frame of its angles. In the EPH
/// frame, `x` is along the eccentricity vector (toward the periapsis), `y`
/// along the semi-latus rectum (a quarter turn ahead), and the third axis
/// along the angular momentum.
fn ephFrameToElementsFrame(it: Elements, x_eph: f64, y_eph: f64) vec.Vec {
    const w = it.lop - it.lan;
    // Turn by the argument of periapsis, still in the orbit plane: now the
    // first axis is toward the ascending node.
    const toward_node = x_eph * @cos(w) - y_eph * @sin(w);
    const ahead_of_node = x_eph * @sin(w) + y_eph * @cos(w);
    // Tilt by the inclination around the line of nodes, then turn by the
    // longitude of the node.
    return .{
        toward_node * @cos(it.lan) - ahead_of_node * @cos(it.i) * @sin(it.lan),
        toward_node * @sin(it.lan) + ahead_of_node * @cos(it.i) * @cos(it.lan),
        ahead_of_node * @sin(it.i),
    };
}

/// The eccentric anomaly, by bisection and then Newton's method, which
/// alone may run away on a long ellipse.
fn eccAnom(anomaly: f64, e: f64) f64 {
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
