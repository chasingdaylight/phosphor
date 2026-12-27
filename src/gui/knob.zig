//! Draws a dial: a disk with a notch that shows how far it is turned.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");

pub const Colors = struct { rim: Canvas.Color, face: Canvas.Color, notch: Canvas.Color };

/// Of the radius.
const face_share = 0.88;
const notch_from = 0.42;
const notch_to = 0.74;
const notch_half = 0.075;

/// `turns` are clockwise from the top.
pub fn draw(canvas: *Canvas, box: Box, turns: f64, colors: Colors) void {
    canvas.sync();
    const radius = @as(f64, @floatFromInt(@min(box.width, box.height))) / 2;
    if (radius < 2) return;
    const middle_x = @as(f64, @floatFromInt(box.x)) + @as(f64, @floatFromInt(box.width)) / 2;
    const middle_y = @as(f64, @floatFromInt(box.y)) + @as(f64, @floatFromInt(box.height)) / 2;
    const way = [2]f64{ @sin(turns * std.math.tau), -@cos(turns * std.math.tau) };
    const seen = canvas.within(box);
    for (seen.top..seen.bottom) |y| {
        const row = canvas.row(@intCast(y));
        for (seen.left..seen.right) |x| {
            const dx = @as(f64, @floatFromInt(x)) + 0.5 - middle_x;
            const dy = @as(f64, @floatFromInt(y)) + 0.5 - middle_y;
            const away = @sqrt(dx * dx + dy * dy);
            const inside = covered(radius - away);
            if (inside == 0) continue;
            const along = std.math.clamp(dx * way[0] + dy * way[1], radius * notch_from, radius * notch_to);
            const beside = std.math.hypot(dx - way[0] * along, dy - way[1] * along);
            var color = mix(colors.rim, colors.face, covered(radius * face_share - away));
            color = mix(color, colors.notch, covered(@max(radius * notch_half, 0.8) - beside));
            row[x] = mix(row[x], color, inside);
        }
    }
}

/// How much of a pixel is inside an edge that is so far away.
fn covered(distance: f64) f64 {
    return std.math.clamp(distance + 0.5, 0, 1);
}

fn mix(under: Canvas.Color, over: Canvas.Color, part: f64) Canvas.Color {
    if (part <= 0) return under;
    var made: Canvas.Color = 0;
    for ([_]u5{ 0, 8, 16 }) |shift| {
        const a: f64 = @floatFromInt((under >> shift) & 0xff);
        const b: f64 = @floatFromInt((over >> shift) & 0xff);
        made |= @as(Canvas.Color, @intFromFloat(@round(a + (b - a) * part))) << shift;
    }
    return made;
}

/// Clockwise from the top, in turns, where a point is seen from the middle
/// of the box; null too near to it to tell.
pub fn turnsAt(box: Box, x: i32, y: i32) ?f64 {
    const dx = @as(f64, @floatFromInt(2 * (x - box.x) - box.width)) / 2;
    const dy = @as(f64, @floatFromInt(2 * (y - box.y) - box.height)) / 2;
    if (std.math.hypot(dx, dy) < 3) return null;
    return std.math.atan2(dx, -dy) / std.math.tau;
}
