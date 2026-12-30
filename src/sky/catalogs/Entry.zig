//! A star from a downloaded catalog, in the same units for every catalog.
const std = @import("std");
const physical = @import("../../constants/physical.zig");
const star_matching = @import("../../constants/star_matching.zig").catalog;
const Csv = @import("../Csv.zig");

const Entry = @This();

pub const ReadError = error{ OutOfMemory, NotThisCatalog };

/// The numbers in the Bright Star and Henry Draper catalogs, 0 for none.
hr: u32 = 0,
hd: u32 = 0,
/// Radians, for the year 2000.
ra: f64,
dec: f64,
/// Radians per year, to the east and the north.
motion: ?[2]f64 = null,
/// Light years; null if not well measured.
distance: ?f64 = null,
/// Kilometers per second, away from us.
radial_velocity: ?f64 = null,
magnitude: ?f64 = null,
spectral: []const u8 = "",

const milliarcsecond = 1e-3 * physical.arc_second;

/// Degrees for the year `epoch`, and thousandths of an arc second per year,
/// those to the east as on the sky.
pub fn at(epoch: f64, ra: f64, dec: f64, east: ?f64, north: ?f64) Entry {
    var entry: Entry = .{ .ra = std.math.degreesToRadians(ra), .dec = std.math.degreesToRadians(dec) };
    const motion: [2]f64 = .{ (east orelse return entry) * milliarcsecond, (north orelse return entry) * milliarcsecond };
    const years = physical.star_epoch - epoch;
    entry.ra += motion[0] * years / @cos(entry.dec);
    entry.dec += motion[1] * years;
    entry.motion = motion;
    return entry;
}

/// From a parallax and its error in thousandths of an arc second.
pub fn distanceFromParallax(parallax: ?f64, parallax_error: ?f64) ?f64 {
    const angle = parallax orelse return null;
    if (!(angle > 0) or angle < star_matching.min_parallax_ratio * (parallax_error orelse return null)) return null;
    return physical.parsec / physical.light_year / (angle / 1000);
}

/// From a column with one of these names.
pub fn number(csv: *const Csv, names: []const []const u8) ?f64 {
    return for (names) |name| {
        if (csv.number(name)) |value| break value;
    } else null;
}
