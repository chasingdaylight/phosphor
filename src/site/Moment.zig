//! What a clock on the wall shows: a moment of Universal Time, and the
//! zone of the clock.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const Zone = @import("time_zone.zig").Zone;

const Moment = @This();

/// From the beginning of 1970, Universal Time.
seconds: f64,
zone: Zone,

pub fn now(io: std.Io, zone: Zone) Moment {
    const read = std.Io.Clock.real.now(io);
    return .{ .seconds = @as(f64, @floatFromInt(read.toMilliseconds())) / std.time.ms_per_s, .zone = zone };
}

pub fn later(moment: Moment, seconds: f64) Moment {
    return .{ .seconds = moment.seconds + seconds, .zone = moment.zone };
}

pub fn julianDate(moment: Moment) f64 {
    return physical.unix_epoch + moment.seconds / physical.seconds_per_day;
}

/// The Julian date at which the clock shows `hours` on the present local
/// day, by the summer or winter time of that hour.
pub fn today(moment: Moment, hours: f64) f64 {
    const midnight = @floor((moment.seconds + moment.zone.offsetAt(moment.seconds)) / physical.seconds_per_day) * physical.seconds_per_day;
    return physical.unix_epoch + moment.zone.universal(midnight + hours * std.time.s_per_hour) / physical.seconds_per_day;
}
