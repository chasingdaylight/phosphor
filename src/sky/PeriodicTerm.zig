//! A periodic change of an orbit element about its mean.
const std = @import("std");

const PeriodicTerm = @This();

pub const Element = enum { axis, eccentricity, inclination, longitude, periapsis, node };

of: Element,
/// In the unit of the element; angles in degrees.
size: f64,
/// Degrees; its sine is taken.
at_j2000: f64,
per_day: f64 = 0,

/// The sum of the waves for each element.
pub fn sum(waves: []const PeriodicTerm, days: f64) std.EnumArray(Element, f64) {
    var sums: std.EnumArray(Element, f64) = .initFill(0);
    for (waves) |wave| {
        const angle = @mod(wave.at_j2000 + wave.per_day * days, 360);
        sums.getPtr(wave.of).* += wave.size * @sin(std.math.degreesToRadians(angle));
    }
    return sums;
}
