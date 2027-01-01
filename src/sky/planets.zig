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
const PeriodicTerm = @import("PeriodicTerm.zig");
const planet_waves = @import("../constants/planet_waves.zig");
const planets_constants = @import("../constants/planets.zig");

/// Meters from the Sun, on the equator of J2000; null if it is no planet. The
/// Earth stands for the middle of the Earth and the Moon.
pub fn fromSun(name: Name, ticks: f64) ?Ellipse {
    const time = clock.centuries(ticks);
    const far_weight = @max(planets_constants.near_from - time, time - planets_constants.near_to, 0) / planets_constants.transition;
    if (far_weight == 0) return ellipseAt(planets_constants.near(name) orelse return null, time, planet_waves.of(name));
    const far_ellipse = ellipseAt(planets_constants.far(name) orelse return null, time, &.{});
    return if (far_weight >= 1) far_ellipse else ellipseAt(planets_constants.near(name).?, time, planet_waves.of(name)).lerp(far_ellipse, far_weight);
}

fn ellipseAt(elements: Elements, time: f64, waves: []const PeriodicTerm) Ellipse {
    const radians = std.math.degreesToRadians;
    const clamped_time = clock.clampCenturies(time);
    const perturbations = PeriodicTerm.sum(waves, time * physical.days_per_century);
    const perihelion = elements.perihelion.at(clamped_time) + perturbations.get(.periapsis);
    const perturbation = elements.perturbation;
    const perturbation_angle = radians(perturbation.degrees_per_century * clamped_time);
    const anomaly = @mod(elements.longitude.at(time), 360) + perturbations.get(.longitude) - perihelion +
        perturbation.quadratic * clamped_time * clamped_time + perturbation.cosine * @cos(perturbation_angle) + perturbation.sine * @sin(perturbation_angle);
    return kepler.ellipse(.{
        .a = (elements.axis.at(clamped_time) + perturbations.get(.axis)) * physical.astronomical_unit,
        .e = elements.eccentricity.at(clamped_time) + perturbations.get(.eccentricity),
        .i = radians(elements.inclination.at(clamped_time) + perturbations.get(.inclination)),
        .node = radians(elements.node.at(clamped_time) + perturbations.get(.node)),
        .periapsis = radians(perihelion),
        .anomaly = radians(anomaly),
    }).rotated(ecliptic.to_equator);
}
