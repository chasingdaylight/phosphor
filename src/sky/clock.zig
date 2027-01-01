//! The clock of the solar system: ticks of 1/600 second from the epoch J2000,
//! noon of 2000-01-01.
const std = @import("std");
const physical = @import("../constants/physical.zig");

pub const ticks_per_day = physical.ticks_per_second * physical.seconds_per_day;

/// Centuries from today, roughly, for which the powers of time in the
/// formulas are good. Beyond, they stop growing.
const max_centuries = 60.0;

pub fn fromJed(jed: f64) f64 {
    return (jed - physical.jdj2k) * ticks_per_day;
}

/// From days since J2000.
pub fn fromMjdJpl(mjd: f64) f64 {
    return mjd * ticks_per_day;
}

pub fn toJed(ticks: f64) f64 {
    return physical.jdj2k + ticks / ticks_per_day;
}

/// Centuries from J2000.
pub fn centuries(ticks: f64) f64 {
    return ticks / ticks_per_day / physical.days_per_century;
}

pub fn centuriesAt(jed: f64) f64 {
    return (jed - physical.jdj2k) / physical.days_per_century;
}

/// Centuries for slow changes, limited so that they stay reasonable at any
/// date.
pub fn clampCenturies(time: f64) f64 {
    return std.math.clamp(time, -max_centuries, max_centuries);
}
