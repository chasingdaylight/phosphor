//! The planets' moons, on ellipses whose nodes and perihelia go around.
//! From 1960 to 2040 most are within 0.5 degrees of their true
//! directions, Phobos, Miranda and Hyperion within a few degrees, and
//! the small outer moons of Jupiter, which the Sun disturbs, within 5
//! to 35.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const vec = @import("../render/vec.zig");
const clock = @import("clock.zig");
const kepler = @import("kepler.zig");
const Name = @import("Name.zig").Name;
const table = @import("../constants/moons.zig");

/// The planet it goes around; null if it is no moon in the table.
pub fn parentOf(name: Name) ?Name {
    return (table.of(name) orelse return null).parent;
}

/// Meters from the planet, on the equator of J2000; null if it is no
/// moon in the table.
pub fn fromParent(name: Name, ticks: f64) ?vec.Vec {
    const moon = table.of(name) orelse return null;
    const radians = std.math.degreesToRadians;
    const days = clock.centuries(ticks) * physical.days_per_century;
    const periapsis = angleAt(moon.periapsis, days);
    const place = kepler.place(.{
        .a = moon.axis_km * 1000,
        .e = moon.eccentricity,
        .i = radians(moon.inclination),
        .node = angleAt(moon.node, days),
        .periapsis = periapsis,
        .anomaly = angleAt(moon.longitude, days) + radians(moon.swing.size) * @sin(angleAt(moon.swing.angle, days)) - periapsis,
    });
    const ra, const dec = .{ radians(moon.pole_ra), radians(moon.pole_dec) };
    const zero: vec.Vec = .{ -@sin(ra), @cos(ra), 0 };
    const pole: vec.Vec = .{ @cos(dec) * @cos(ra), @cos(dec) * @sin(ra), @sin(dec) };
    return vec.add(vec.scale(zero, place[0]), vec.add(vec.scale(vec.cross(pole, zero), place[1]), vec.scale(pole, place[2])));
}

fn angleAt(angle: table.Angle, days: f64) f64 {
    return std.math.degreesToRadians(@mod(angle.at_j2000 + angle.per_day * days, 360));
}
