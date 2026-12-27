//! A star as a downloaded catalog has it, whatever the catalog's units.
const std = @import("std");
const physical = @import("../../constants/physical.zig");
const matching = @import("../../constants/star_matching.zig").catalog;
const Csv = @import("../Csv.zig");

const Entry = @This();

pub const ReadError = error{ OutOfMemory, NotThisCatalog };

/// The numbers in the Bright Star and the Henry Draper catalogs, 0 for
/// none.
hr: u32 = 0,
hd: u32 = 0,
/// Radians, for the year 2000.
ra: f64,
dec: f64,
/// Radians in a year, to the east and the north.
motion: ?[2]f64 = null,
/// Light years; null if it is not well measured.
distance: ?f64 = null,
/// Kilometers in a second, away from us.
away: ?f64 = null,
magnitude: ?f64 = null,
spectral: []const u8 = "",

const milli = 1e-3 * physical.arc_second;

/// Degrees for the year `epoch`, and thousandths of an arc second in a
/// year, those to the east on the sky.
pub fn at(epoch: f64, ra: f64, dec: f64, east: ?f64, north: ?f64) Entry {
    var entry: Entry = .{ .ra = std.math.degreesToRadians(ra), .dec = std.math.degreesToRadians(dec) };
    const motion: [2]f64 = .{ (east orelse return entry) * milli, (north orelse return entry) * milli };
    const years = physical.star_epoch - epoch;
    entry.ra += motion[0] * years / @cos(entry.dec);
    entry.dec += motion[1] * years;
    entry.motion = motion;
    return entry;
}

/// From a parallax and its error in thousandths of an arc second.
pub fn farOff(parallax: ?f64, off: ?f64) ?f64 {
    const angle = parallax orelse return null;
    if (!(angle > 0) or angle < matching.well_measured * (off orelse return null)) return null;
    return physical.parsec / physical.light_year / (angle / 1000);
}

/// Of a column that has one name or another.
pub fn number(csv: *const Csv, names: []const []const u8) ?f64 {
    return for (names) |name| {
        if (csv.number(name)) |value| break value;
    } else null;
}
