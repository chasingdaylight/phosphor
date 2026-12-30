//! The cove lights, on one button: it fades them up or down, stops a fade
//! halfway, and then turns it back. They follow operator time, not show time;
//! see pace.zig.
const std = @import("std");
const cove = @import("room_lights").cove;

const CoveLights = @This();

/// 0 is dark, 1 all the way up.
level: f64 = 0,
/// Where the fade goes, or last went.
up: bool = false,
fading: bool = false,

pub fn press(lights: *CoveLights) void {
    lights.fading = !lights.fading;
    if (lights.fading) lights.up = !lights.up;
}

/// All the way up or down, from where they are.
pub fn fade(lights: *CoveLights, up: bool) void {
    lights.up = up;
    lights.fading = lights.level != @as(f64, if (up) 1 else 0);
}

/// At the same rate wherever the fade began.
pub fn advance(lights: *CoveLights, seconds: f64) void {
    if (!lights.fading) return;
    const delta = seconds / cove.fade_seconds;
    lights.level = std.math.clamp(if (lights.up) lights.level + delta else lights.level - delta, 0, 1);
    if (lights.level == @as(f64, if (lights.up) 1 else 0)) lights.fading = false;
}

/// Share of their full light.
pub fn light(lights: CoveLights) f32 {
    return @floatCast(std.math.pow(f64, lights.level, cove.dimmer));
}
