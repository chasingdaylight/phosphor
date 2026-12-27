//! The site's time zone: this computer's, or one of the IANA Time Zone
//! Database.
const std = @import("std");
const os = @import("../os.zig");
const seconds_per_day = @import("../constants/physical.zig").seconds_per_day;
const most_seconds = @import("../constants/time_zones.zig").most_seconds;
const Zones = @import("tz/Zones.zig");

pub const Zone = union(enum) {
    /// By the rules of the operating system.
    computer,
    /// Always so many seconds ahead of Universal Time.
    fixed: f64,
    named: Zones.Zone,

    /// How far local time is ahead of Universal Time, summer time included,
    /// in seconds, at a time in seconds from the beginning of 1970.
    pub fn offsetAt(zone: Zone, seconds: f64) f64 {
        return switch (zone) {
            .computer => os.localTimeOffsetAt(seconds),
            .fixed => |offset| offset,
            .named => |named| @floatFromInt(named.offsetAt(@intFromFloat(@round(std.math.clamp(seconds, -most_seconds, most_seconds))))),
        };
    }

    /// The Universal Time at which the clocks show `local`, both in seconds
    /// from the beginning of 1970. Of an hour that comes twice it is the one
    /// or the other; one that is left out counts on from before it, or back
    /// from after it.
    pub fn universal(zone: Zone, local: f64) f64 {
        const near = local - zone.offsetAt(local);
        return local - zone.offsetAt(near);
    }

    /// The next midnight by the clocks there, in seconds from the beginning
    /// of 1970.
    pub fn midnightAfter(zone: Zone, seconds: f64) f64 {
        const day = @floor((seconds + zone.offsetAt(seconds)) / seconds_per_day);
        return zone.universal((day + 1) * seconds_per_day);
    }
};
