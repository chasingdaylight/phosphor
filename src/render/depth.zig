//! Depth cueing: things get dimmer with distance from the viewer.
//!
//! A model gives a point the brightness b, which stands for the light
//! `strength(b)`, as in the compiled models. What is seen is that divided by
//! the distance in meters, or by its square, up to full brightness. That the
//! original divided this way is a guess, but it fits the advice to give such
//! models 0.35 to 0.4: these reach full brightness at about 5 light years,
//! and 1 does at 1100.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const table = @import("../constants/depth.zig").table;

/// The power of the distance; 0 is no depth cueing.
pub const Power = u2;

/// Interpolates between the entries around `x`, and extrapolates beyond the
/// ends.
fn between(comptime from: usize, comptime to: usize, x: f64) f64 {
    var i: usize = 1;
    while (i + 1 < table.len and x > table[i][from]) i += 1;
    const a = table[i - 1];
    const b = table[i];
    return a[to] + (x - a[from]) / (b[from] - a[from]) * (b[to] - a[to]);
}

pub fn strength(brightness: f64) f64 {
    if (!(brightness > 0)) return 0;
    return @exp2(between(0, 1, @min(brightness, 1)));
}

/// The brightness for a strength as stored in compiled models.
pub fn brightnessOf(stored: f64) f64 {
    if (!(stored > 0)) return 0;
    return std.math.clamp(between(1, 0, @log2(stored)), 0, 1);
}

/// The brightness that is seen as `light` (1 is full) at `distance` light
/// years.
pub fn brightnessAt(light: f64, power: Power, distance: f64) f32 {
    return @floatCast(brightnessOf(light * std.math.pow(f64, distance * physical.light_year, @floatFromInt(power))));
}

/// How bright `brightness` looks at `distance` light years.
pub fn seen(brightness: f64, power: Power, distance: f64) f64 {
    if (power == 0) return brightness;
    const meters = distance * physical.light_year;
    if (!(meters > 0)) return if (brightness > 0) 1 else 0;
    return @min(1, strength(brightness) / std.math.pow(f64, meters, @floatFromInt(power)));
}
