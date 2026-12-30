//! How the theater is built and lit, the projector beam, and the time code.
const std = @import("std");
const room_lights = @import("room_lights");
const beam_constants = @import("../constants/beam.zig");
const sizes = @import("../constants/theater.zig");
const seating = @import("seating.zig");
const Rate = @import("../show/frame_rate.zig").Rate;

const Settings = @This();

diameter: f64 = sizes.defaults.diameter,
/// Degrees that the dome and the floor lean to the front.
tilt: f64 = sizes.defaults.tilt,
/// Height of the dome rim over the middle of the floor.
rim: f64 = sizes.defaults.rim,
/// Degrees of sky that the dome shows.
field: f64 = sizes.defaults.field,
/// Percent.
light: f64 = sizes.defaults.light,
/// Light of the room with the house lights off and on, as on a fader: 0 is pitch
/// black, 100 fully lit.
dark: f64 = sizes.defaults.dark,
bright: f64 = sizes.defaults.bright,
/// How much light the seats throw back, in percent.
reflectivity: f64 = sizes.defaults.reflectivity,
/// Color of the cove lights, as on the screen of a computer: 0 to 255.
cove_red: f64 = sizes.defaults.cove_red,
cove_green: f64 = sizes.defaults.cove_green,
cove_blue: f64 = sizes.defaults.cove_blue,
/// Seconds in which the flash of the strobe fades to dark.
taper: f64 = sizes.defaults.taper,
/// Thickness of the projector beam in percent.
beam: f64 = sizes.defaults.beam,
/// Its brightness in percent.
brightness: f64 = sizes.defaults.brightness,
/// How green it is, in percent: 0 is white.
saturation: f64 = sizes.defaults.saturation,
seats: seating.Plan = sizes.defaults.seats,
/// Pictures per second until a show sets another rate.
render_fps: f64 = sizes.defaults.render_fps,
/// Frames per second to expect from the time code that the show follows. The
/// code itself does not tell.
sync_fps: Rate = sizes.defaults.sync_fps,
/// Whether that code is drop-frame at 29.97 and 59.94.
sync_dropframe: bool = sizes.defaults.sync_dropframe,

/// The numeric settings, by field name.
pub const Number = enum {
    diameter,
    tilt,
    rim,
    field,
    light,
    dark,
    bright,
    reflectivity,
    cove_red,
    cove_green,
    cove_blue,
    taper,
    beam,
    brightness,
    saturation,
    render_fps,

    /// Least and most. The diameter also limits the rim.
    pub fn range(number: Number) [2]f64 {
        return switch (number) {
            .diameter => .{ sizes.min.diameter, sizes.max.diameter },
            .tilt => .{ sizes.min.tilt, sizes.max.tilt },
            .rim => .{ sizes.min.rim, highestRim(sizes.max.diameter) },
            .field => .{ sizes.min.field, sizes.max.field },
            .light, .brightness => .{ sizes.min.percent, sizes.max.percent },
            .reflectivity => .{ 0, sizes.max.percent },
            .dark, .bright, .saturation => .{ 0, sizes.max.share },
            .cove_red, .cove_green, .cove_blue => .{ 0, sizes.max.color },
            .taper => .{ 0, sizes.max.taper },
            .render_fps => .{ sizes.min.render_fps, sizes.max.render_fps },
            .beam => .{ 100 * beam_constants.min_width, 100 * beam_constants.max_width },
        };
    }

    pub fn clamp(number: Number, value: f64) f64 {
        const min, const max = number.range();
        return std.math.clamp(value, min, max);
    }

    /// Null if it is not a number or out of range.
    pub fn read(number: Number, text: []const u8) ?f64 {
        const value = std.fmt.parseFloat(f64, text) catch return null;
        const min, const max = number.range();
        return if (value >= min and value <= max) value else null;
    }

    pub fn fieldPtr(number: Number, settings: *Settings) *f64 {
        return switch (number) {
            inline else => |tag| &@field(settings, @tagName(tag)),
        };
    }
};

/// See `Rate.speed`.
pub fn syncSpeed(settings: Settings) f64 {
    return settings.sync_fps.speed(settings.sync_dropframe);
}

pub fn highestRim(diameter: f64) f64 {
    return diameter * sizes.max.rim_share;
}

pub fn radius(settings: Settings) f64 {
    return settings.diameter / 2;
}

/// Thickness of the beam, 1 being `beam_constants.sharp_sigma`.
pub fn beamWidth(settings: Settings) f32 {
    return @floatCast(settings.beam / 100);
}

pub fn beamBrightness(settings: Settings) f32 {
    return @floatCast(settings.brightness / 100);
}

/// Parts of the full light of the room that the darkness and the house lights
/// give.
pub fn roomLight(settings: Settings, house: bool) [2]f32 {
    return if (house) .{ 0, faderLight(settings.bright) } else .{ faderLight(settings.dark), 0 };
}

/// Light at a place of the fader in percent.
fn faderLight(place: f64) f32 {
    return @floatCast(std.math.pow(f64, place / 100, room_lights.fader));
}

/// Light of the cove lights, `level` being their share of full light. The house
/// lights outshine them.
pub fn coveLight(settings: Settings, level: f32, house: bool) [3]f32 {
    if (house) return @splat(0);
    var light: [3]f32 = undefined;
    for (&light, [_]f64{ settings.cove_red, settings.cove_green, settings.cove_blue }) |*part, value| {
        part.* = level * @as(f32, @floatCast(srgbToLinear(value / sizes.max.color)));
    }
    return light;
}

/// Screen value to light, by the sRGB curve.
fn srgbToLinear(value: f64) f64 {
    return if (value <= 0.04045) value / 12.92 else std.math.pow(f64, (value + 0.055) / 1.055, 2.4);
}

/// Rise of the floor per meter toward the back.
pub fn slope(settings: Settings) f64 {
    return @tan(std.math.degreesToRadians(settings.tilt));
}

pub fn clamped(settings: Settings) Settings {
    var result = settings;
    for (std.enums.values(Number)) |number| {
        const value = number.fieldPtr(&result);
        value.* = number.clamp(value.*);
    }
    result.rim = @min(result.rim, highestRim(result.diameter));
    return result;
}
