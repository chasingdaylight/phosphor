//! The moons of the planets, on ellipses whose nodes and perihelia go around,
//! and which change by waves where something disturbs the moon. From 1960 to
//! 2040, nearly all are within 1.5 degrees of their true directions, most
//! within 0.5; the four that go around Jupiter backward are within 6, and
//! half the time within 1.5.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const clock = @import("clock.zig");
const Ellipse = @import("Ellipse.zig");
const kepler = @import("kepler.zig");
const Name = @import("Name.zig").Name;
const PeriodicTerm = @import("PeriodicTerm.zig");
const moon_waves = @import("../constants/moon_waves.zig");
const moons_constants = @import("../constants/moons.zig");

/// The planet it goes around; null for a moon not in the table.
pub fn parentOf(name: Name) ?Name {
    return (moons_constants.of(name) orelse return null).parent;
}

/// Meters from the planet, on the equator of J2000; null for a moon not in
/// the table.
pub fn fromParent(name: Name, ticks: f64) ?Ellipse {
    const moon = moons_constants.of(name) orelse return null;
    const radians = std.math.degreesToRadians;
    const time = clock.centuries(ticks);
    const clamped_time = clock.clampCenturies(time);
    const days = time * physical.days_per_century;
    const perturbations = PeriodicTerm.sum(moon_waves.of(name), days);
    const periapsis = moon.periapsis.at(days) + radians(perturbations.get(.periapsis));
    const longitude = moon.longitude.at(days) + radians(perturbations.get(.longitude) + moon.quadratic * clamped_time * clamped_time);
    const on_plane = kepler.ellipse(.{
        .a = (moon.axis_km + perturbations.get(.axis)) * 1000,
        .e = std.math.clamp(moon.eccentricity + perturbations.get(.eccentricity), 0, moons_constants.max_eccentricity),
        .i = radians(moon.inclination + perturbations.get(.inclination)),
        .node = moon.node.at(days) + radians(perturbations.get(.node)),
        .periapsis = periapsis,
        .anomaly = longitude - periapsis,
    });
    const ra, const dec = .{ radians(moon.pole_ra), radians(moon.pole_dec) };
    const zero: vec.Vec = .{ -@sin(ra), @cos(ra), 0 };
    const pole = vec.direction(ra, dec);
    return on_plane.rotated(mat.transpose(.{ zero, vec.cross(pole, zero), pole }));
}
