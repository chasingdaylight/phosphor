//! A fixed ellipse around another body, by the numbers and in the order
//! the planet editor has them. Angles are in degrees, on the
//! ecliptic and equinox of J2000.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const clock = @import("clock.zig");
const ecliptic = @import("ecliptic.zig");
const Ellipse = @import("Ellipse.zig");
const kepler = @import("kepler.zig");
const Name = @import("Name.zig").Name;

const Orbit = @This();

/// The Julian date of the mean longitude.
epoch: f64,
inclination: f64,
/// Longitude of the ascending node.
node: f64,
/// Longitude of the perihelion.
perihelion: f64,
/// Half the long axis, in astronomical units.
axis: f64,
/// The time to go around, in years of 365.2422 days.
year: f64,
eccentricity: f64,
/// Mean longitude at the epoch.
longitude: f64,
parent: Name = .sun,

/// False if nothing can move so.
pub fn possible(orbit: Orbit) bool {
    return orbit.axis > 0 and orbit.year > 0 and orbit.eccentricity >= 0 and orbit.eccentricity < 1;
}

/// Meters from the parent, on the equator of J2000.
pub fn ellipse(orbit: Orbit, ticks: f64) Ellipse {
    const radians = std.math.degreesToRadians;
    const period = orbit.year * physical.days_per_tropical_year * clock.ticks_per_day;
    const turns = (ticks - clock.fromJed(orbit.epoch)) / period;
    return kepler.ellipse(.{
        .a = orbit.axis * physical.astronomical_unit,
        .e = orbit.eccentricity,
        .i = radians(orbit.inclination),
        .node = radians(orbit.node),
        .periapsis = radians(orbit.perihelion),
        .anomaly = radians(orbit.longitude - orbit.perihelion) + std.math.tau * turns,
    }).turned(ecliptic.to_equator);
}
