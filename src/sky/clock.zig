//! The clock of the solar system: ticks of 1/600 second from the first moment
//! of the year 2000.
const std = @import("std");
const physical = @import("../constants/physical.zig");

pub const ticks_per_day = physical.ticks_per_second * physical.seconds_per_day;

/// Centuries from today, roughly, for which the powers of time in the
/// formulas are good. Beyond, they stop growing.
const max_centuries = 60.0;

pub fn fromJed(jed: f64) f64 {
    return (jed - physical.year_2000) * ticks_per_day;
}

pub fn toJed(ticks: f64) f64 {
    return physical.year_2000 + ticks / ticks_per_day;
}

/// Centuries from J2000, which is noon of the first day of the clock.
pub fn centuries(ticks: f64) f64 {
    return (ticks / ticks_per_day - (physical.j2000 - physical.year_2000)) / physical.days_per_century;
}

pub fn centuriesAt(jed: f64) f64 {
    return (jed - physical.j2000) / physical.days_per_century;
}

/// Centuries for slow changes, limited so that they stay reasonable at any
/// date.
pub fn clampCenturies(time: f64) f64 {
    return std.math.clamp(time, -max_centuries, max_centuries);
}
