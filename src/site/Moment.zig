//! What a clock on the wall shows: a moment of Universal Time, and how
//! far the site's own time is ahead of it.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const os = @import("../os.zig");

const Moment = @This();

/// From the beginning of 1970, Universal Time.
seconds: f64,
/// What to add for local time, summer time included, in seconds.
offset: f64,

pub fn now(io: std.Io) Moment {
    const read = std.Io.Clock.real.now(io);
    return .{ .seconds = @as(f64, @floatFromInt(read.toMilliseconds())) / std.time.ms_per_s, .offset = os.localTimeOffset() };
}

pub fn later(moment: Moment, seconds: f64) Moment {
    return .{ .seconds = moment.seconds + seconds, .offset = moment.offset };
}

pub fn julianDate(moment: Moment) f64 {
    return physical.unix_epoch + moment.seconds / physical.seconds_per_day;
}

/// The Julian date of `hours` after the last local midnight.
pub fn today(moment: Moment, hours: f64) f64 {
    const days = @floor((moment.seconds + moment.offset) / physical.seconds_per_day);
    return physical.unix_epoch + days + (hours * std.time.s_per_hour - moment.offset) / physical.seconds_per_day;
}
