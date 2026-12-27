//! How the theater is built and lit, and the projector beam.
const std = @import("std");
const display = @import("../constants/display.zig");
const sizes = @import("../constants/theater.zig");
const seating = @import("seating.zig");

const Settings = @This();

diameter: f64 = sizes.usual.diameter,
/// Degrees that the dome and the floor lean to the front.
tilt: f64 = sizes.usual.tilt,
/// Height of the dome rim over the middle of the floor.
rim: f64 = sizes.usual.rim,
/// Degrees of sky that the dome shows.
field: f64 = sizes.usual.field,
/// Percent.
light: f64 = sizes.usual.light,
/// Thickness of the projector beam in percent.
beam: f64 = sizes.usual.beam,
/// Its brightness in percent.
brightness: f64 = sizes.usual.brightness,
seats: seating.Plan = sizes.usual.seats,

/// The numeric settings, by field name.
pub const Number = enum {
    diameter,
    tilt,
    rim,
    field,
    light,
    beam,
    brightness,

    /// Least and most. The diameter also limits the rim.
    pub fn range(number: Number) [2]f64 {
        return switch (number) {
            .diameter => .{ sizes.least.diameter, sizes.most.diameter },
            .tilt => .{ sizes.least.tilt, sizes.most.tilt },
            .rim => .{ sizes.least.rim, highestRim(sizes.most.diameter) },
            .field => .{ sizes.least.field, sizes.most.field },
            .light, .brightness => .{ sizes.least.percent, sizes.most.percent },
            .beam => .{ 100 * display.least_width, 100 * display.most_width },
        };
    }

    pub fn clamp(number: Number, value: f64) f64 {
        const least, const most = number.range();
        return std.math.clamp(value, least, most);
    }

    /// Null if it is not a number or out of range.
    pub fn read(number: Number, text: []const u8) ?f64 {
        const value = std.fmt.parseFloat(f64, text) catch return null;
        const least, const most = number.range();
        return if (value >= least and value <= most) value else null;
    }

    pub fn in(number: Number, settings: *Settings) *f64 {
        return switch (number) {
            inline else => |tag| &@field(settings, @tagName(tag)),
        };
    }
};

pub fn highestRim(diameter: f64) f64 {
    return diameter * sizes.most.rim_share;
}

pub fn radius(settings: Settings) f64 {
    return settings.diameter / 2;
}

/// Thickness of the beam, 1 being `display.sharp_sigma`.
pub fn beamWidth(settings: Settings) f32 {
    return @floatCast(settings.beam / 100);
}

pub fn beamBrightness(settings: Settings) f32 {
    return @floatCast(settings.brightness / 100);
}

/// Rise of the floor per meter toward the back.
pub fn slope(settings: Settings) f64 {
    return @tan(std.math.degreesToRadians(settings.tilt));
}

pub fn within(settings: Settings) Settings {
    var kept = settings;
    for (std.enums.values(Number)) |number| {
        const value = number.in(&kept);
        value.* = number.clamp(value.*);
    }
    kept.rim = @min(kept.rim, highestRim(kept.diameter));
    return kept;
}
