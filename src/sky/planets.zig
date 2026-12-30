//! The places of the planets, on ellipses that change slowly. One table is
//! better for 1800 to 2050, the other holds from 3000 BC to 3000 AD; between
//! them, one passes into the other. The first, with the waves of Jupiter and
//! Saturn, is good to 0.05 degrees, and for these two to 0.1 at worst. The
//! other is good to 0.4, and for the inner planets to a few hundredths.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const clock = @import("clock.zig");
const ecliptic = @import("ecliptic.zig");
const Elements = @import("Elements.zig");
const Ellipse = @import("Ellipse.zig");
const kepler = @import("kepler.zig");
const Name = @import("Name.zig").Name;
const Wave = @import("Wave.zig");
const planet_waves = @import("../constants/planet_waves.zig");
const tables = @import("../constants/planets.zig");

/// Meters from the Sun, on the equator of J2000; null if it is no planet. The
/// Earth stands for the middle of the Earth and the Moon.
pub fn fromSun(name: Name, ticks: f64) ?Ellipse {
    const time = clock.centuries(ticks);
    const outside = @max(tables.near_from - time, time - tables.near_to, 0) / tables.passing;
    if (outside == 0) return at(tables.near(name) orelse return null, time, planet_waves.of(name));
    const there = at(tables.far(name) orelse return null, time, &.{});
    return if (outside >= 1) there else at(tables.near(name).?, time, planet_waves.of(name)).between(there, outside);
}

fn at(elements: Elements, time: f64, waves: []const Wave) Ellipse {
    const radians = std.math.degreesToRadians;
    const slow = clock.limited(time);
    const more = Wave.sum(waves, time * physical.days_per_century);
    const perihelion = elements.perihelion.at(slow) + more.get(.periapsis);
    const sway = elements.sway;
    const swing = radians(sway.degrees_per_century * slow);
    const anomaly = @mod(elements.longitude.at(time), 360) + more.get(.longitude) - perihelion +
        sway.square * slow * slow + sway.cosine * @cos(swing) + sway.sine * @sin(swing);
    return kepler.ellipse(.{
        .a = (elements.axis.at(slow) + more.get(.axis)) * physical.astronomical_unit,
        .e = elements.eccentricity.at(slow) + more.get(.eccentricity),
        .i = radians(elements.inclination.at(slow) + more.get(.inclination)),
        .node = radians(elements.node.at(slow) + more.get(.node)),
        .periapsis = radians(perihelion),
        .anomaly = radians(anomaly),
    }).turned(ecliptic.to_equator);
}
