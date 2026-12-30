//! The time zone of the site: that of this computer, or one from the IANA
//! Time Zone Database.
const std = @import("std");
const os = @import("../os.zig");
const seconds_per_day = @import("../constants/physical.zig").seconds_per_day;
const max_seconds = @import("../constants/time_zone_data.zig").most_seconds;
const Zones = @import("tz/Zones.zig");

pub const Zone = union(enum) {
    /// By the rules of the operating system.
    computer,
    /// A constant number of seconds ahead of Universal Time.
    fixed: f64,
    named: Zones.Zone,

    /// Seconds that local time is ahead of Universal Time, daylight saving time included,
    /// at a time in seconds since the start of 1970.
    pub fn offsetAt(zone: Zone, seconds: f64) f64 {
        return switch (zone) {
            .computer => os.localTimeOffsetAt(seconds),
            .fixed => |offset| offset,
            .named => |named| @floatFromInt(named.offsetAt(@intFromFloat(@round(std.math.clamp(seconds, -max_seconds, max_seconds))))),
        };
    }

    /// The Universal Time at which the clocks show `local`, both in seconds since
    /// the start of 1970. An hour that comes twice gives either one; a skipped
    /// hour counts on from before it, or back from after it.
    pub fn toUniversal(zone: Zone, local: f64) f64 {
        const estimate = local - zone.offsetAt(local);
        return local - zone.offsetAt(estimate);
    }

    /// The next local midnight, in seconds since the start of 1970.
    pub fn midnightAfter(zone: Zone, seconds: f64) f64 {
        const day = @floor((seconds + zone.offsetAt(seconds)) / seconds_per_day);
        return zone.toUniversal((day + 1) * seconds_per_day);
    }
};
