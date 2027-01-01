//! The strobe: one flash for each press of its button. It follows operator
//! time, as the cove lights do.
const std = @import("std");
const strobe = @import("room_lights").strobe;

const Strobe = @This();

/// Seconds since the flash; null in the dark.
age: ?f64 = null,
/// Not yet seen: the first step does not count, however long it is.
fresh: bool = false,
/// Seconds in which it fades to dark, after `strobe.hold`.
taper: f64 = 0,

pub fn flash(taper: f64) Strobe {
    return .{ .age = 0, .fresh = true, .taper = taper };
}

pub fn advance(it: *Strobe, seconds: f64) void {
    const age = it.age orelse return;
    if (seconds <= 0) return;
    if (!it.fresh) it.age = if (age + seconds < strobe.hold + it.taper) age + seconds else null;
    it.fresh = false;
}

/// Share of its full light.
pub fn light(it: Strobe) f32 {
    const age = it.age orelse return 0;
    if (age <= strobe.hold) return 1;
    const fade_progress = (age - strobe.hold) / it.taper;
    if (!(fade_progress < 1)) return 0;
    // Down to nothing at the end, however long the taper is.
    const end = @exp(-@as(f64, strobe.steepness));
    return @floatCast((@exp(-strobe.steepness * fade_progress) - end) / (1 - end));
}
