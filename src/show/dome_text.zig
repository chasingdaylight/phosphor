//! Text for the audience: `show ... /dome` writes it with the object
//! `dome1` to `dome4` of its slot. Where and how large is a guess.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const names = @import("names.zig");
const Stage = @import("Stage.zig");

pub const slots = 4;

/// Of the object, in light years.
const distance = 10.0 / physical.light_year;
/// Of a character, as a part of the distance.
const usual_width = 0.04;
/// Of a line, likewise; one that is longer gets smaller characters.
const most_width = 1.2;
/// Of the first slot's line above the springline, and how far below it the
/// next one is, in degrees.
const first_height = 40.0;
const line_height = 7.0;
/// Turns the text, which stands along +z, up to the +y of its space.
const upright = -90.0;

fn nameOf(slot: u8) ?[]const u8 {
    const all = [slots][]const u8{ "dome1", "dome2", "dome3", "dome4" };
    return if (slot >= 1 and slot <= slots) all[slot - 1] else null;
}

/// Blanks in front move the text to the right. Nothing happens for a slot
/// there is not.
pub fn put(arena: std.mem.Allocator, stage: *Stage, slot: u8, text: []const u8) error{OutOfMemory}!void {
    const index = try stage.declare(nameOf(slot) orelse return);
    const body = &stage.bodies.items[index];
    const line = std.mem.trimEnd(u8, text, " ");
    const count: f64 = @floatFromInt(@max(line.len, 1));
    const width = @min(usual_width, most_width / count);
    const up = std.math.degreesToRadians(first_height - line_height * @as(f64, @floatFromInt(slot - 1)));
    body.builtin = true;
    body.shape = try names.textShape(arena, line);
    body.drawn = .obstinate;
    body.values.set(.attitude, .{ 0, 0, upright });
    // A character is one meter wide.
    const scale = width * distance * physical.light_year;
    body.values.set(.scale, @splat(scale));
    body.values.set(.position, .{ -count * width / 2 * distance, @sin(up) * distance, -@cos(up) * distance });
}

pub fn clear(stage: *Stage, slot: u8) void {
    const index = stage.find(nameOf(slot) orelse return) orelse return;
    stage.bodies.items[index].drawn = null;
}
