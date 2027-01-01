//! Where the bodies of the solar system are. The files of `../constants/`
//! name the sources of their numbers; all are in `../data/sources.md`.
const physical = @import("../constants/physical.zig");
const vec = @import("../render/vec.zig");
const clock = @import("clock.zig");
const Ellipse = @import("Ellipse.zig");
const halley = @import("../constants/halley.zig").orbit;
const lunar = @import("lunar.zig");
const moons = @import("moons.zig");
const planets = @import("planets.zig");
pub const Name = @import("Name.zig").Name;
pub const SmallBodies = @import("SmallBodies.zig");

const Sky = @This();

/// Distance of the Earth from the middle of Earth and Moon, as a part of the
/// way to the Moon.
const earth_barycenter_fraction = 1.0 / (1.0 + physical.earth_per_moon);

/// The bodies of the operator.
slots: SmallBodies = .{},

/// Light years from the Sun, on the equator of J2000, at a Julian date.
pub fn position(sky: *const Sky, name: Name, jed: f64) vec.Vec {
    return vec.scale(sky.metersFromSun(name, clock.fromJed(jed)), 1.0 / physical.light_year);
}

/// The body it goes around.
pub fn parentOf(sky: *const Sky, name: Name) Name {
    if (name == .moon) return .earth;
    if (SmallBodies.indexOf(name)) |index| return sky.slots.list[index].orbit.parent;
    return moons.parentOf(name) orelse .sun;
}

/// The path of a body around its parent, in meters on the equator of J2000.
/// Null for the Sun.
pub fn orbit(sky: *const Sky, name: Name, jed: f64) ?Ellipse {
    const ticks = clock.fromJed(jed);
    if (name == .sun) return null;
    if (name == .halley) return halley.ellipse(ticks);
    if (name == .moon) {
        const before = lunar.fromEarth(ticks - moon_velocity_seconds / 2.0 * physical.ticks_per_second);
        const after = lunar.fromEarth(ticks + moon_velocity_seconds / 2.0 * physical.ticks_per_second);
        const velocity = vec.scale(vec.sub(after, before), 1.0 / moon_velocity_seconds);
        return .ofMotion(lunar.fromEarth(ticks), velocity, physical.earth_moon_gravity);
    }
    if (SmallBodies.indexOf(name)) |index| return sky.slots.list[index].orbit.ellipse(ticks);
    return planets.fromSun(name, ticks) orelse moons.fromParent(name, ticks);
}

/// The time in which the Moon's speed is measured.
const moon_velocity_seconds = 600.0;

/// Meters from the Sun.
fn metersFromSun(sky: *const Sky, name: Name, ticks: f64) vec.Vec {
    if (name == .sun) return .{ 0, 0, 0 };
    if (name == .halley) return halley.ellipse(ticks).position();
    if (planets.fromSun(name, ticks)) |ellipse| {
        const found = ellipse.position();
        return if (name == .earth) vec.sub(found, vec.scale(lunar.fromEarth(ticks), earth_barycenter_fraction)) else found;
    }
    const from_parent = if (name == .moon)
        lunar.fromEarth(ticks)
    else if (SmallBodies.indexOf(name)) |index|
        sky.slots.list[index].orbit.ellipse(ticks).position()
    else
        moons.fromParent(name, ticks).?.position();
    // No orbit goes around a slot's body, so that this ends.
    return vec.add(sky.metersFromSun(sky.parentOf(name), ticks), from_parent);
}
