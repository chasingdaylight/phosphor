//! Attitudes: right ascension, declination and heading in degrees,
//! as the rotation Rz(ra) Ry(-dec) Rx(hdg). It turns the +x axis to
//! (ra, dec). An object's own axes are +x forward, +y left, +z up;
//! the observer's forward is the zenith.
const std = @import("std");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const clock = @import("../sky/clock.zig");
const precession = @import("../sky/precession.zig");

fn radians(degrees: f64) f64 {
    return std.math.degreesToRadians(degrees);
}

pub fn toMatrix(angles: [3]f64) mat.Mat {
    return mat.mul(
        mat.rotZ(radians(angles[0])),
        mat.mul(mat.rotY(-radians(angles[1])), mat.rotX(radians(angles[2]))),
    );
}

/// The angles of a rotation. At a pole, where right ascension and
/// heading turn the same axis, all of the turn is heading.
pub fn fromMatrix(m: mat.Mat) [3]f64 {
    const dec = std.math.asin(std.math.clamp(m[2][0], -1, 1));
    const ra = if (@abs(m[2][0]) > 1 - 1e-12) 0 else std.math.atan2(m[1][0], m[0][0]);
    const level = mat.mul(mat.rotZ(ra), mat.rotY(-dec));
    const roll = mat.mul(mat.transpose(level), m);
    const heading = std.math.atan2(roll[2][1], roll[1][1]);
    const degrees = std.math.radiansToDegrees;
    return .{ degrees(ra), degrees(dec), degrees(heading) };
}

/// `angles` turned by yaw, pitch and roll about its own axes.
pub fn turned(angles: [3]f64, turn: [3]f64) [3]f64 {
    return fromMatrix(mat.mul(toMatrix(angles), toMatrix(turn)));
}

/// Angles on the equator of a date to those on that of J2000.
pub fn fromDate(angles: [3]f64, jed: f64) [3]f64 {
    return fromMatrix(mat.mul(precession.toJ2000(clock.centuriesAt(jed)), toMatrix(angles)));
}

/// The opposite.
pub fn toDate(angles: [3]f64, jed: f64) [3]f64 {
    return fromMatrix(mat.mul(mat.transpose(precession.toJ2000(clock.centuriesAt(jed))), toMatrix(angles)));
}

/// The same angles, each within half a turn of the wanted one.
pub fn near(angles: [3]f64, wanted: [3]f64) [3]f64 {
    var moved = angles;
    for (&moved, wanted) |*angle, goal| angle.* += 360 * @round((goal - angle.*) / 360);
    return moved;
}

/// Right ascension and declination of a direction; null for zero.
pub fn toward(direction: vec.Vec) ?[2]f64 {
    const d = vec.normalize(direction) orelse return null;
    return .{
        std.math.radiansToDegrees(std.math.atan2(d[1], d[0])),
        std.math.radiansToDegrees(std.math.asin(std.math.clamp(d[2], -1, 1))),
    };
}

/// The opposite: `distance` along right ascension and declination.
pub fn away(ra: f64, dec: f64, distance: f64) vec.Vec {
    const a = radians(ra);
    const d = radians(dec);
    return vec.scale(.{ @cos(d) * @cos(a), @cos(d) * @sin(a), @sin(d) }, distance);
}

/// The attitude a fraction `t` of the shortest way from `a` to `b`.
pub fn blend(a: [3]f64, b: [3]f64, t: f64) [3]f64 {
    if (t <= 0) return a;
    if (t >= 1) return b;
    const from = toMatrix(a);
    const way = mat.mul(mat.transpose(from), toMatrix(b));
    const trace = way[0][0] + way[1][1] + way[2][2];
    const angle = std.math.acos(std.math.clamp((trace - 1) / 2, -1, 1));
    if (angle < 1e-9) return b;
    const axis = vec.normalize(.{
        way[2][1] - way[1][2],
        way[0][2] - way[2][0],
        way[1][0] - way[0][1],
    }) orelse halfTurnAxis(way);
    return fromMatrix(mat.mul(from, mat.about(axis, angle * t)));
}

/// The axis of a rotation by 180 degrees: m = 2 a a' - 1.
fn halfTurnAxis(m: mat.Mat) vec.Vec {
    var best: usize = 0;
    for (1..3) |i| {
        if (m[i][i] > m[best][best]) best = i;
    }
    var axis = m[best];
    axis[best] += 1;
    return vec.normalize(axis) orelse .{ 1, 0, 0 };
}
