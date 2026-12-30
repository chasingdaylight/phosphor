//! How Jupiter and Saturn change their orbits, for `../sky/planets.zig`.
//!
//! Source: our own fit to positions and speeds of 1800 to 2050 from JPL's
//! Horizons, <https://ssd.jpl.nasa.gov/horizons/>; see `../data/sources.md`.
//! Fitted values: do not edit by hand.
const Name = @import("../sky/Name.zig").Name;
const PeriodicTerm = @import("../sky/PeriodicTerm.zig");

/// Degrees and astronomical units, to be added to
/// `near` of `planets.zig`. What has no speed is a constant.
pub fn of(name: Name) []const PeriodicTerm {
    return switch (name) {
        .jupiter => &.{
            .{ .of = .axis, .size = -0.000169, .at_j2000 = 90 },
            .{ .of = .eccentricity, .size = -0.000041, .at_j2000 = 90 },
            .{ .of = .eccentricity, .size = 0.000536, .at_j2000 = 32.23, .per_day = 0.0158956 },
            .{ .of = .eccentricity, .size = 0.000097, .at_j2000 = 24.18, .per_day = 0.0656934 },
            .{ .of = .eccentricity, .size = 0.000075, .at_j2000 = 95.28, .per_day = 0.0019426 },
            .{ .of = .eccentricity, .size = 0.000037, .at_j2000 = 6.8, .per_day = 0.1154026 },
            .{ .of = .inclination, .size = -0.0001, .at_j2000 = 90 },
            .{ .of = .longitude, .size = -0.0038, .at_j2000 = 90 },
            .{ .of = .longitude, .size = 0.0346, .at_j2000 = 281.66, .per_day = 0.0160474 },
            .{ .of = .longitude, .size = 0.0394, .at_j2000 = 178.92, .per_day = 0.0027929 },
            .{ .of = .longitude, .size = 0.0185, .at_j2000 = 147.25, .per_day = 0.099199 },
            .{ .of = .longitude, .size = 0.0136, .at_j2000 = 163.23, .per_day = 0.0496417 },
            .{ .of = .longitude, .size = 0.0077, .at_j2000 = 223.91, .per_day = 0.0656833 },
            .{ .of = .longitude, .size = 0.0067, .at_j2000 = 131.01, .per_day = 0.1488071 },
            .{ .of = .periapsis, .size = -0.3547, .at_j2000 = 90 },
            .{ .of = .periapsis, .size = 0.8943, .at_j2000 = 133.12, .per_day = 0.0163466 },
            .{ .of = .periapsis, .size = 0.1636, .at_j2000 = 202.07, .per_day = 0.0328468 },
            .{ .of = .periapsis, .size = 0.1327, .at_j2000 = 112.18, .per_day = 0.0659167 },
            .{ .of = .periapsis, .size = 0.4128, .at_j2000 = 103.22, .per_day = 0.0011892 },
            .{ .of = .periapsis, .size = 0.0553, .at_j2000 = 190.67, .per_day = 0.0826139 },
            .{ .of = .periapsis, .size = 0.0475, .at_j2000 = 95.91, .per_day = 0.1153251 },
            .{ .of = .node, .size = 0.0057, .at_j2000 = 90 },
        },
        .saturn => &.{
            .{ .of = .axis, .size = 0.01548, .at_j2000 = 90 },
            .{ .of = .eccentricity, .size = 0.001009, .at_j2000 = 90 },
            .{ .of = .eccentricity, .size = 0.002036, .at_j2000 = 30.2, .per_day = 0.0830499 },
            .{ .of = .eccentricity, .size = 0.001457, .at_j2000 = 39.05, .per_day = 0.0332617 },
            .{ .of = .eccentricity, .size = 0.000506, .at_j2000 = 286.55, .per_day = 0.0659474 },
            .{ .of = .eccentricity, .size = 0.000444, .at_j2000 = 101.21, .per_day = 0.0152995 },
            .{ .of = .eccentricity, .size = 0.000989, .at_j2000 = 311.15, .per_day = 0.0014498 },
            .{ .of = .eccentricity, .size = 0.000156, .at_j2000 = 255, .per_day = 0.1152189 },
            .{ .of = .inclination, .size = 0.0004, .at_j2000 = 90 },
            .{ .of = .longitude, .size = 0.0181, .at_j2000 = 90 },
            .{ .of = .longitude, .size = 0.1497, .at_j2000 = 343.92, .per_day = 0.049618 },
            .{ .of = .longitude, .size = 0.0819, .at_j2000 = 102.3, .per_day = 0.016085 },
            .{ .of = .longitude, .size = 0.1027, .at_j2000 = 5.24, .per_day = 0.0027036 },
            .{ .of = .longitude, .size = 0.0406, .at_j2000 = 326.76, .per_day = 0.0991735 },
            .{ .of = .longitude, .size = 0.019, .at_j2000 = 42.62, .per_day = 0.0656306 },
            .{ .of = .periapsis, .size = -0.1014, .at_j2000 = 90 },
            .{ .of = .periapsis, .size = 2.0039, .at_j2000 = 303.83, .per_day = 0.0831562 },
            .{ .of = .periapsis, .size = 1.0951, .at_j2000 = 327.58, .per_day = 0.0337235 },
            .{ .of = .periapsis, .size = 0.9984, .at_j2000 = 214.73, .per_day = 0.0164259 },
            .{ .of = .periapsis, .size = 0.4227, .at_j2000 = 8.02, .per_day = 0.0656719 },
            .{ .of = .periapsis, .size = 0.2085, .at_j2000 = 13.93, .per_day = 0.1156398 },
            .{ .of = .node, .size = -0.0021, .at_j2000 = 90 },
        },
        else => &.{},
    };
}
