//! Draws a dial: a disk with a notch that shows its turn.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");

pub const Colors = struct { rim: Canvas.Color, face: Canvas.Color, notch: Canvas.Color };

/// Share of the radius.
const face_fraction = 0.88;
const notch_from = 0.42;
const notch_to = 0.74;
const notch_half = 0.075;

/// `turns` is clockwise from the top.
pub fn draw(canvas: *Canvas, box: Box, turns: f64, colors: Colors) void {
    canvas.sync();
    const radius = @as(f64, @floatFromInt(@min(box.width, box.height))) / 2;
    if (radius < 2) return;
    const middle_x = @as(f64, @floatFromInt(box.x)) + @as(f64, @floatFromInt(box.width)) / 2;
    const middle_y = @as(f64, @floatFromInt(box.y)) + @as(f64, @floatFromInt(box.height)) / 2;
    const direction = [2]f64{ @sin(turns * std.math.tau), -@cos(turns * std.math.tau) };
    const visible = canvas.clipToCanvas(box);
    for (visible.top..visible.bottom) |y| {
        const row = canvas.row(@intCast(y));
        for (visible.left..visible.right) |x| {
            const dx = @as(f64, @floatFromInt(x)) + 0.5 - middle_x;
            const dy = @as(f64, @floatFromInt(y)) + 0.5 - middle_y;
            const distance = @sqrt(dx * dx + dy * dy);
            const inside = coverage(radius - distance);
            if (inside == 0) continue;
            const along = std.math.clamp(dx * direction[0] + dy * direction[1], radius * notch_from, radius * notch_to);
            const notch_distance = std.math.hypot(dx - direction[0] * along, dy - direction[1] * along);
            var color = mix(colors.rim, colors.face, coverage(radius * face_fraction - distance));
            color = mix(color, colors.notch, coverage(@max(radius * notch_half, 0.8) - notch_distance));
            row[x] = mix(row[x], color, inside);
        }
    }
}

/// How much of a pixel is inside an edge at this distance.
fn coverage(distance: f64) f64 {
    return std.math.clamp(distance + 0.5, 0, 1);
}

fn mix(under: Canvas.Color, over: Canvas.Color, part: f64) Canvas.Color {
    if (part <= 0) return under;
    var result: Canvas.Color = 0;
    for ([_]u5{ 0, 8, 16 }) |shift| {
        const a: f64 = @floatFromInt((under >> shift) & 0xff);
        const b: f64 = @floatFromInt((over >> shift) & 0xff);
        result |= @as(Canvas.Color, @intFromFloat(@round(a + (b - a) * part))) << shift;
    }
    return result;
}
