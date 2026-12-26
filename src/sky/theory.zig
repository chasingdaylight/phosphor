//! Where the bodies are, by analytical theories of the Digistar's
//! time: VSOP87 for the planets, ELP 2000-82 for the Moon, and
//! ellipses for the rest. Positions are in astronomical units from
//! the Sun, on the equator of J2000.
const std = @import("std");
const vec = @import("../render/vec.zig");
const Name = @import("Name.zig").Name;
const kepler = @import("kepler.zig");
const moon = @import("tables/moon.zig");
const moons = @import("tables/moons.zig").moons;

pub const j2000 = 2451545.0;
pub const au_km = 149597870.7;
const arc_second = std.math.pi / 648000.0;

const Series = [3][]const []const [3]f64;

/// The theories hold for some thousands of years. Beyond, the powers
/// of time stop growing, so that the planets stay on their orbits.
const longest = 4.0;

pub fn position(name: Name, jed: f64) vec.Vec {
    const days = jed - j2000;
    return switch (name) {
        .sun => .{ 0, 0, 0 },
        .mercury => planet(&@import("tables/mercury.zig").series, days),
        .venus => planet(&@import("tables/venus.zig").series, days),
        .earth => planet(&@import("tables/earth.zig").series, days),
        .mars => planet(&@import("tables/mars.zig").series, days),
        .jupiter => planet(&@import("tables/jupiter.zig").series, days),
        .saturn => planet(&@import("tables/saturn.zig").series, days),
        .uranus => planet(&@import("tables/uranus.zig").series, days),
        .neptune => planet(&@import("tables/neptune.zig").series, days),
        .pluto => toEquator(pluto(days)),
        .halley => toEquator(halley(days)),
        .moon => vec.add(position(.earth, jed), toEquator(vec.scale(fromEarth(days), 1.0 / au_km))),
        else => satellite(name, jed),
    };
}

fn planet(series: *const Series, days: f64) vec.Vec {
    const time = days / 365250;
    const grown = std.math.clamp(time, -longest, longest);
    var place: vec.Vec = undefined;
    for (&place, series) |*slot, powers| {
        var total: f64 = 0;
        var power: f64 = 1;
        for (powers) |terms| {
            var sum: f64 = 0;
            for (terms) |term| sum += term[0] * @cos(term[1] + term[2] * time);
            total += sum * power;
            power *= grown;
        }
        slot.* = total;
    }
    return toEquator(place);
}

/// VSOP87's ecliptic to the equator, from the theory's own notice.
fn toEquator(v: vec.Vec) vec.Vec {
    return .{
        v[0] + 0.000000440360 * v[1] - 0.000000190919 * v[2],
        -0.000000479966 * v[0] + 0.917482137087 * v[1] - 0.397776982902 * v[2],
        0.397776982902 * v[1] + 0.917482137087 * v[2],
    };
}

fn polynomial(factors: [5]f64, time: f64) f64 {
    const grown = std.math.clamp(time, -10 * longest, 10 * longest);
    var total = factors[0] + factors[1] * time;
    var power = grown;
    for (factors[2..]) |factor| {
        power *= grown;
        total += factor * power;
    }
    return total;
}

/// The Moon from the Earth, in kilometers on the ecliptic of J2000.
fn fromEarth(days: f64) vec.Vec {
    const time = days / 36525;
    const grown = std.math.clamp(time, -10 * longest, 10 * longest);
    var polar: vec.Vec = undefined;
    for (&polar, moon.series) |*slot, powers| {
        var total: f64 = 0;
        var power: f64 = 1;
        for (powers) |terms| {
            var sum: f64 = 0;
            for (terms) |term| sum += term[0] * @sin(polynomial(term[1..6].*, time));
            total += sum * power;
            power *= grown;
        }
        slot.* = total;
    }
    const longitude = polar[0] * arc_second + polynomial(moon.longitude, time);
    const latitude = polar[1] * arc_second;
    const x = polar[2] * @cos(latitude) * @cos(longitude);
    const y = polar[2] * @cos(latitude) * @sin(longitude);
    const z = polar[2] * @sin(latitude);
    // From the ecliptic of date, as in the theory's subroutine.
    const p = (0.10180391e-4 + (0.47020439e-6 + (-0.5417367e-9 + (-0.2507948e-11 + 0.463486e-14 * grown) * grown) * grown) * grown) * grown;
    const q = (-0.113469002e-3 + (0.12372674e-6 + (0.1265417e-8 + (-0.1371808e-11 - 0.320334e-14 * grown) * grown) * grown) * grown) * grown;
    const r = 2 * @sqrt(1 - p * p - q * q);
    const pq = 2 * p * q;
    const pp = 1 - 2 * p * p;
    const qq = 1 - 2 * q * q;
    return .{
        pp * x + pq * y + p * r * z,
        pq * x + qq * y - q * r * z,
        -p * r * x + q * r * y + (pp + qq - 1) * z,
    };
}

/// E. M. Standish's mean elements (JPL, 1992), made for 1800 to 2050.
fn pluto(days: f64) vec.Vec {
    const time = days / 36525;
    const degrees = std.math.degreesToRadians;
    const periapsis = degrees(224.06891629 - 0.04062942 * std.math.clamp(time, -10, 10));
    return kepler.place(.{
        .a = 39.48211675,
        .e = 0.24882730,
        .i = degrees(17.14001206),
        .node = degrees(110.30393684 - 0.01183482 * std.math.clamp(time, -10, 10)),
        .periapsis = periapsis,
        .anomaly = degrees(238.92903833 + 145.20780515 * time) - periapsis,
    });
}

/// The orbit at the return of 1986, by JPL Horizons for 1986-02-09. It
/// is not the comet's orbit at its other returns.
fn halley(days: f64) vec.Vec {
    const degrees = std.math.degreesToRadians;
    const node = degrees(58.85993640671803);
    return kepler.place(.{
        .a = 17.94283564013973,
        .e = 0.9672792271749998,
        .i = degrees(162.2422242700916),
        .node = node,
        .periapsis = node + degrees(111.8655480539208),
        .anomaly = degrees(0.01296783438787702) * (days + j2000 - 2446470.958961021),
    });
}

fn satellite(name: Name, jed: f64) vec.Vec {
    const days = jed - j2000;
    const it = for (moons) |one| {
        if (std.mem.eql(u8, one.name, @tagName(name))) break one;
    } else unreachable;
    const periapsis = it.periapsis + it.periapsis_motion * days;
    const place = kepler.place(.{
        .a = it.a_km / au_km,
        .e = it.e,
        .i = it.i,
        .node = it.node + it.node_motion * days,
        .periapsis = periapsis,
        .anomaly = it.longitude + it.motion * days - periapsis,
    });
    const ra, const dec = it.pole;
    const x: vec.Vec = .{ -@sin(ra), @cos(ra), 0 };
    const z: vec.Vec = .{ @cos(dec) * @cos(ra), @cos(dec) * @sin(ra), @sin(dec) };
    const turned = vec.add(vec.scale(x, place[0]), vec.add(vec.scale(vec.cross(z, x), place[1]), vec.scale(z, place[2])));
    return vec.add(position(Name.find(it.center).?, jed), turned);
}
