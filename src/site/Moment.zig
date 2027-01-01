//! What a wall clock shows: a moment of Universal Time, and the time zone of
//! the clock.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const Zone = @import("time_zone.zig").Zone;

const Moment = @This();

/// Universal Time since the start of 1970.
seconds: f64,
zone: Zone,

pub fn now(io: std.Io, zone: Zone) Moment {
    const timestamp = std.Io.Clock.real.now(io);
    return .{ .seconds = @as(f64, @floatFromInt(timestamp.toMilliseconds())) / std.time.ms_per_s, .zone = zone };
}

pub fn plusSeconds(moment: Moment, seconds: f64) Moment {
    return .{ .seconds = moment.seconds + seconds, .zone = moment.zone };
}

pub fn julianDate(moment: Moment) f64 {
    return physical.unix_epoch + moment.seconds / physical.seconds_per_day;
}

/// The Julian date at which the clock shows `hours` on the current local day,
/// by the summer or winter time of that hour.
pub fn julianDateAtHour(moment: Moment, hours: f64) f64 {
    const midnight = @floor((moment.seconds + moment.zone.offsetAt(moment.seconds)) / physical.seconds_per_day) * physical.seconds_per_day;
    return physical.unix_epoch + moment.zone.toUniversal(midnight + hours * std.time.s_per_hour) / physical.seconds_per_day;
}
