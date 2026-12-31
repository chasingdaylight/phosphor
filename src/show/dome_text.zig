//! Text for the audience: `show ... /dome` writes it with the object of its
//! slot, `dome1` to `dome4`. The size and the height of line 4 are as a
//! Digistar II has them; the heights of the other lines are guesses.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const show_text = @import("../constants/show_text.zig");
const names = @import("names.zig");
const Stage = @import("Stage.zig");

pub const slots = 4;

/// Distance of the object, in light years.
const distance = 10.0 / physical.light_year;
/// Width of a character, relative to the distance.
const default_width = 0.0458;
/// Width limit of a line, likewise; longer lines get smaller characters.
const max_width = 1.2;
/// Height of the first line above the springline, and the step down to each
/// next line, in degrees.
const first_height = 36.1;
const line_height = 7.0;
/// Turns the text, which stands along +z, up to the +y of its space.
const upright = -90.0;

fn nameOf(slot: u8) ?[]const u8 {
    const all = [slots][]const u8{ "dome1", "dome2", "dome3", "dome4" };
    return if (slot >= 1 and slot <= slots) all[slot - 1] else null;
}

/// Leading blanks move the text to the right. Does nothing for an invalid
/// slot.
pub fn put(stage: *Stage, slot: u8, text: []const u8) error{OutOfMemory}!void {
    const name = nameOf(slot) orelse return;
    try stage.change(.{ .declare = .{ .name = name } });
    const body = stage.find(name).?;
    const line = std.mem.trimEnd(u8, text, " ");
    const count: f64 = @floatFromInt(@max(line.len, 1));
    const width = @min(default_width, max_width / count);
    const up = std.math.degreesToRadians(first_height - line_height * @as(f64, @floatFromInt(slot - 1)));
    try stage.change(.{ .builtin = body });
    try stage.change(.{ .shape = .{ .body = body, .shape = try names.textShape(stage.arena, line) } });
    try stage.change(.{ .draw = .{ .body = body, .frame = .obstinate } });
    try stage.change(.{ .set = .{ .body = body, .prop = .attitude, .value = .{ 0, 0, upright } } });
    const scale = width * distance * physical.light_year / show_text.cell_width;
    try stage.change(.{ .set = .{ .body = body, .prop = .scale, .value = @splat(scale) } });
    const place = .{ -count * width / 2 * distance, @sin(up) * distance, -@cos(up) * distance };
    try stage.change(.{ .set = .{ .body = body, .prop = .position, .value = place } });
}

pub fn clear(stage: *Stage, slot: u8) error{OutOfMemory}!void {
    const index = stage.find(nameOf(slot) orelse return) orelse return;
    try stage.change(.{ .draw = .{ .body = index, .frame = null } });
}
