//! Depth cueing: things get dimmer with distance from the viewer.
//!
//! A model gives a point the brightness b, which stands for the light
//! `strength(b)`, as in the compiled models. That is divided by the distance in
//! meters, or by its square, and brightness is the logarithm of the rest, as
//! with magnitudes. A video of a Digistar II playing `cosmiczoom2.sfa` agrees:
//! its strands of galaxies hardly get dimmer on their way out.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const scale = @import("../constants/depth.zig");
const table = scale.table;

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

/// The brightness in a model that looks like `brightness` at `distance` light
/// years.
pub fn brightnessAt(brightness: f64, power: Power, distance: f64) f32 {
    if (!(brightness > 0)) return 0;
    const light = std.math.pow(f64, 10, (brightness - scale.at_one) * scale.decades);
    return @floatCast(brightnessOf(light * std.math.pow(f64, distance * physical.light_year, @floatFromInt(power))));
}

/// How bright `brightness` looks at `distance` light years.
pub fn seen(brightness: f64, power: Power, distance: f64) f64 {
    if (power == 0) return brightness;
    const meters = distance * physical.light_year;
    if (!(brightness > 0)) return 0;
    if (!(meters > 0)) return 1;
    const light = strength(brightness) / std.math.pow(f64, meters, @floatFromInt(power));
    return std.math.clamp(scale.at_one + std.math.log10(light) / scale.decades, 0, 1);
}
