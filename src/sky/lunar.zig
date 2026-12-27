//! Where the Moon is, by the larger terms of a lunar theory. Good to
//! 0.01 degrees and 20 km for centuries around today, and to 0.1
//! degrees for 4000 years.
const std = @import("std");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const clock = @import("clock.zig");
const ecliptic = @import("ecliptic.zig");
const precession = @import("precession.zig");
const theory = @import("../constants/lunar.zig");

/// The angle in radians.
fn at(angle: theory.Angle, time: f64) f64 {
    const slow = clock.limited(time);
    const curve = slow * slow * (angle[2] + slow * (angle[3] + slow * angle[4]));
    return std.math.degreesToRadians(@mod(angle[0] + angle[1] * time + curve, 360));
}

/// The Moon from the Earth in meters, at a time of the clock, on the
/// equator of J2000.
pub fn fromEarth(ticks: f64) vec.Vec {
    const time = clock.centuries(ticks);
    const slow = clock.limited(time);
    const eccentricity = theory.eccentricity[0] + theory.eccentricity[1] * slow + theory.eccentricity[2] * slow * slow;
    const shrinks = [3]f64{ 1, eccentricity, eccentricity * eccentricity };
    const mean = at(theory.mean_longitude, time);
    const angles = [4]f64{ at(theory.elongation, time), at(theory.sun_anomaly, time), at(theory.moon_anomaly, time), at(theory.from_node, time) };
    const moon, const node = .{ angles[2], angles[3] };
    const venus, const jupiter, const flattening = .{ at(theory.by_venus, time), at(theory.by_jupiter, time), at(theory.by_flattening, time) };

    const along_more = theory.added_longitude;
    const up_more = theory.added_latitude;
    var longitude = along_more.venus * @sin(venus) + along_more.mean_less_node * @sin(mean - node) + along_more.jupiter * @sin(jupiter);
    var latitude = up_more.mean * @sin(mean) + up_more.flattening * @sin(flattening) +
        (up_more.venus_less_node * @sin(venus - node) + up_more.venus_and_node * @sin(venus + node)) +
        up_more.mean_less_moon * @sin(mean - moon) + up_more.mean_and_moon * @sin(mean + moon);
    var distance: f64 = theory.mean_distance;
    for (theory.terms) |term| {
        const shrunk = shrinks[@intFromFloat(@abs(term.sun))];
        const angle = angleOf(term, angles);
        longitude += shrunk * term.longitude * @sin(angle);
        distance += shrunk * term.distance * @cos(angle);
    }
    for (theory.latitude_terms) |term| {
        latitude += shrinks[@intFromFloat(@abs(term.sun))] * term.latitude * @sin(angleOf(term, angles));
    }

    const along = mean + std.math.degreesToRadians(longitude * 1e-6);
    const up = std.math.degreesToRadians(latitude * 1e-6);
    const on_ecliptic: vec.Vec = .{
        distance * @cos(up) * @cos(along),
        distance * @cos(up) * @sin(along),
        distance * @sin(up),
    };
    // It is on the ecliptic and equinox of the date.
    return mat.apply(precession.toJ2000(time), ecliptic.toEquatorAt(on_ecliptic, precession.tilt(time)));
}

fn angleOf(term: anytype, angles: [4]f64) f64 {
    return term.elongation * angles[0] + term.sun * angles[1] + term.moon * angles[2] + term.node * angles[3];
}
