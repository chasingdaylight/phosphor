//! An angle that grows evenly: degrees at J2000, and degrees per day.
const std = @import("std");

const DailyAngle = @This();

at_j2000: f64,
per_day: f64 = 0,

/// Radians, `days` after J2000.
pub fn at(angle: DailyAngle, days: f64) f64 {
    return std.math.degreesToRadians(@mod(angle.at_j2000 + angle.per_day * days, 360));
}
