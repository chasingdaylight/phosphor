//! A fixed ellipse around another body, with the numbers of the planet editor
//! in their order. Angles are in degrees, on the ecliptic and equinox of
//! J2000.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const clock = @import("clock.zig");
const ecliptic = @import("ecliptic.zig");
const Ellipse = @import("Ellipse.zig");
const kepler = @import("kepler.zig");
const Name = @import("Name.zig").Name;

const Orbit = @This();

/// When the mean longitude holds, in days since J2000 (the JPL modified
/// Julian date): the Julian date less 2451545.
epoch_mjd_jpl: f64,
inclination: f64,
/// Longitude of the ascending node.
lan: f64,
/// Longitude of the periapsis.
lop: f64,
/// Semi-major axis, in astronomical units.
sma: f64,
/// In tropical years (365.2422 days).
period: f64,
ecc: f64,
/// Mean longitude at the epoch.
mean_lon: f64,
parent: Name = .sun,

/// The epoch for a Julian date, as the files and the editor have it.
pub fn mjdJplOf(jd: f64) f64 {
    return jd - physical.jdj2k;
}

/// False if nothing can move this way.
pub fn isValid(orbit: Orbit) bool {
    return orbit.sma > 0 and orbit.period > 0 and orbit.ecc >= 0 and orbit.ecc < 1;
}

/// Meters from the parent, on the equator of J2000.
pub fn ellipse(orbit: Orbit, ticks: f64) Ellipse {
    const radians = std.math.degreesToRadians;
    const period = orbit.period * physical.days_per_tropical_year * clock.ticks_per_day;
    const turns = (ticks - clock.fromMjdJpl(orbit.epoch_mjd_jpl)) / period;
    return kepler.ellipse(.{
        .a = orbit.sma * physical.astronomical_unit,
        .e = orbit.ecc,
        .i = radians(orbit.inclination),
        .lan = radians(orbit.lan),
        .lop = radians(orbit.lop),
        .M = radians(orbit.mean_lon - orbit.lop) + std.math.tau * turns,
    }).rotated(ecliptic.to_equator);
}
