//! Where the Moon is, by the larger terms of a lunar theory. Good to
//! 0.01 degrees and 20 km for centuries around today, and to 0.1
//! degrees for 4000 years.
const std = @import("std");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const clock = @import("clock.zig");
const ecliptic = @import("ecliptic.zig");
const precession = @import("precession.zig");
const lunar_constants = @import("../constants/lunar.zig");

/// The angle in radians.
fn at(angle: lunar_constants.Angle, time: f64) f64 {
    const clamped_time = clock.clampCenturies(time);
    const curve = clamped_time * clamped_time * (angle[2] + clamped_time * (angle[3] + clamped_time * angle[4]));
    return std.math.degreesToRadians(@mod(angle[0] + angle[1] * time + curve, 360));
}

/// The Moon from the Earth in meters, at a time of the clock, on the
/// equator of J2000.
pub fn fromEarth(ticks: f64) vec.Vec {
    const time = clock.centuries(ticks);
    const clamped_time = clock.clampCenturies(time);
    const eccentricity = lunar_constants.eccentricity[0] + lunar_constants.eccentricity[1] * clamped_time + lunar_constants.eccentricity[2] * clamped_time * clamped_time;
    const eccentricity_factors = [3]f64{ 1, eccentricity, eccentricity * eccentricity };
    const mean = at(lunar_constants.mean_longitude, time);
    const angles = [4]f64{ at(lunar_constants.elongation, time), at(lunar_constants.sun_anomaly, time), at(lunar_constants.moon_anomaly, time), at(lunar_constants.from_node, time) };
    const moon, const node = .{ angles[2], angles[3] };
    const venus, const jupiter, const flattening = .{ at(lunar_constants.by_venus, time), at(lunar_constants.by_jupiter, time), at(lunar_constants.by_flattening, time) };

    const added_longitude = lunar_constants.added_longitude;
    const added_latitude = lunar_constants.added_latitude;
    var longitude = added_longitude.venus * @sin(venus) + added_longitude.mean_less_node * @sin(mean - node) + added_longitude.jupiter * @sin(jupiter);
    var latitude = added_latitude.mean * @sin(mean) + added_latitude.flattening * @sin(flattening) +
        (added_latitude.venus_less_node * @sin(venus - node) + added_latitude.venus_and_node * @sin(venus + node)) +
        added_latitude.mean_less_moon * @sin(mean - moon) + added_latitude.mean_and_moon * @sin(mean + moon);
    var distance: f64 = lunar_constants.mean_distance;
    for (lunar_constants.terms) |term| {
        const eccentricity_factor = eccentricity_factors[@intFromFloat(@abs(term.sun))];
        const angle = angleOf(term, angles);
        longitude += eccentricity_factor * term.longitude * @sin(angle);
        distance += eccentricity_factor * term.distance * @cos(angle);
    }
    for (lunar_constants.latitude_terms) |term| {
        latitude += eccentricity_factors[@intFromFloat(@abs(term.sun))] * term.latitude * @sin(angleOf(term, angles));
    }

    const ecliptic_longitude = mean + std.math.degreesToRadians(longitude * 1e-6);
    const ecliptic_latitude = std.math.degreesToRadians(latitude * 1e-6);
    const on_ecliptic: vec.Vec = .{
        distance * @cos(ecliptic_latitude) * @cos(ecliptic_longitude),
        distance * @cos(ecliptic_latitude) * @sin(ecliptic_longitude),
        distance * @sin(ecliptic_latitude),
    };
    // It is on the ecliptic and equinox of the date.
    return mat.apply(precession.toJ2000(time), ecliptic.toEquatorAt(on_ecliptic, precession.tilt(time)));
}

fn angleOf(term: anytype, angles: [4]f64) f64 {
    return term.elongation * angles[0] + term.sun * angles[1] + term.moon * angles[2] + term.node * angles[3];
}
