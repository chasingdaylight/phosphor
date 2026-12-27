//! Where the planets are: on ellipses that change slowly. One table is
//! the better for 1800 to 2050, the other holds from 3000 BC to 3000
//! AD, and between them the one passes into the other. They are good to
//! 0.2 and 0.4 degrees, for the inner planets to a few hundredths.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const vec = @import("../render/vec.zig");
const clock = @import("clock.zig");
const ecliptic = @import("ecliptic.zig");
const kepler = @import("kepler.zig");
const Name = @import("Name.zig").Name;
const tables = @import("../constants/planets.zig");

/// Meters from the Sun, on the equator of J2000; null if it is no
/// planet. The Earth's place is the middle of the Earth and the Moon.
pub fn fromSun(name: Name, ticks: f64) ?vec.Vec {
    const time = clock.centuries(ticks);
    const outside = @max(tables.near_from - time, time - tables.near_to, 0) / tables.passing;
    if (outside == 0) return place(tables.near(name) orelse return null, time);
    const there = place(tables.far(name) orelse return null, time);
    return if (outside >= 1) there else vec.lerp(place(tables.near(name).?, time), there, outside);
}

fn place(elements: tables.Elements, time: f64) vec.Vec {
    const radians = std.math.degreesToRadians;
    const slow = clock.limited(time);
    const perihelion = elements.perihelion.at(slow);
    const sway = elements.sway;
    const swing = radians(sway.degrees_per_century * slow);
    const anomaly = @mod(elements.longitude.at(time), 360) - perihelion +
        sway.square * slow * slow + sway.cosine * @cos(swing) + sway.sine * @sin(swing);
    return ecliptic.toEquator(kepler.place(.{
        .a = elements.axis.at(slow) * physical.astronomical_unit,
        .e = elements.eccentricity.at(slow),
        .i = radians(elements.inclination.at(slow)),
        .node = radians(elements.node.at(slow)),
        .periapsis = radians(perihelion),
        .anomaly = radians(anomaly),
    }));
}
