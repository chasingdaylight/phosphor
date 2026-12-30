//! Draws the lettering of the projector as a picture. The shaders only read
//! it: a graphics driver needs seconds to compile one that draws letters.
const std = @import("std");
const projector_mark = @import("../constants/projector_mark.zig");
const size = projector_mark.picture;
const Letter = @import("letter");

pub const pixels = size.columns * size.rows;

/// Side of a pixel, in sides of the square of the mark.
const pixel = 1.0 / @as(f32, size.per_side);

/// Fills in how much of each pixel the letters cover, row by row: 0 to 255.
pub fn draw(covered: *[pixels]u8) void {
    @memset(covered, 0);
    inline for (.{ projector_mark.letters.initials, projector_mark.letters.name, projector_mark.letters.product }) |text| {
        for (text) |letter| add(covered, letter);
    }
}

fn add(covered: *[pixels]u8, letter: Letter) void {
    const left, const top = .{ first(letter.least[0]), first(letter.least[1]) };
    const right = @min(last(letter.most[0]), size.columns);
    const bottom = @min(last(letter.most[1]), size.rows);
    for (top..bottom) |row| for (left..right) |column| {
        const part = coverage(letter, .{ middle(column), middle(row) });
        const slot = &covered[row * size.columns + column];
        slot.* = @max(slot.*, @as(u8, @intFromFloat(@round(255 * part))));
    };
}

/// The first and last pixel that an edge there can touch.
fn first(at: f32) usize {
    return @intFromFloat(@max(@floor(at / pixel) - 1, 0));
}

fn last(at: f32) usize {
    return @intFromFloat(@ceil(at / pixel) + 1);
}

fn middle(index: usize) f32 {
    return (@as(f32, @floatFromInt(index)) + 0.5) * pixel;
}

/// How much of the pixel around `at` is inside the letter, by the distance to
/// its outline.
fn coverage(letter: Letter, at: [2]f32) f32 {
    var min_distance_squared: f32 = std.math.inf(f32);
    var inside = false;
    for (letter.outlines) |outline| {
        var from = outline[outline.len - 1];
        for (outline) |to| {
            const along = [2]f32{ to[0] - from[0], to[1] - from[1] };
            const x = at[0] - from[0];
            const y = at[1] - from[1];
            const part = std.math.clamp((x * along[0] + y * along[1]) / (along[0] * along[0] + along[1] * along[1]), 0, 1);
            const dx = x - part * along[0];
            const dy = y - part * along[1];
            min_distance_squared = @min(min_distance_squared, dx * dx + dy * dy);
            // A level line is never crossed, so this does not divide by 0.
            if ((at[1] < from[1]) != (at[1] < to[1]) and x < y * along[0] / along[1]) inside = !inside;
            from = to;
        }
    }
    const distance = @sqrt(min_distance_squared) / pixel;
    return std.math.clamp(0.5 + if (inside) distance else -distance, 0, 1);
}
