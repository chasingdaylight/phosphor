//! From beam energy to the color of a pixel.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const defaults = @import("../constants/theater.zig").defaults;

pub const Look = struct {
    /// Linear color of a saturated phosphor.
    color: [3]f32 = phosphor(defaults.saturation),
    exposure: f32 = beam_constants.exposure,
    gamma: f32 = beam_constants.gamma,
};

/// Linear color of a saturated phosphor at a beam saturation in percent: evenly
/// between white and green.
pub fn phosphor(percent: f64) [3]f32 {
    const share: f32 = @floatCast(percent / 100);
    var color: [3]f32 = undefined;
    for (&color, beam_constants.white, beam_constants.green) |*part, from, to| part.* = from + (to - from) * share;
    return color;
}

const steps = beam_constants.tone_steps;
const full = beam_constants.full_energy;

/// Colors by energy. Light is 1 - exp(-energy), as a phosphor saturates. The
/// steps are finer toward zero.
pub const Table = struct {
    colors: [steps + 1][3]u8,
    exposure: f32,

    pub fn init(look: Look) Table {
        var table: Table = .{ .colors = undefined, .exposure = look.exposure };
        for (&table.colors, 0..) |*color, i| {
            const root = @as(f32, @floatFromInt(i)) / steps;
            const light = 1 - @exp(-full * root * root);
            for (color, look.color) |*slot, part| {
                const value = std.math.pow(f32, std.math.clamp(light * part, 0, 1), 1 / look.gamma);
                slot.* = @intFromFloat(@round(value * 255));
            }
        }
        return table;
    }

    pub fn of(table: *const Table, energy: f32) [3]u8 {
        const root = @sqrt(@min(@max(energy * table.exposure, 0) / full, 1));
        return table.colors[@intFromFloat(root * steps + 0.5)];
    }
};
