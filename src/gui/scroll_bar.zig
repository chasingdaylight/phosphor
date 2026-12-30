//! The thin bar at the side of a pane that shows how far it is scrolled.
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");

/// The part of `bar` that stands for what shows: `room` of `all`, with
/// `before` ahead of it, in rows or pixels. It is `least` pixels high or
/// more. Null if all fits.
pub fn thumb(bar: Box, all: usize, room: usize, before: usize, least: i32) ?Box {
    if (all <= room or bar.height <= 0) return null;
    const high: f64 = @floatFromInt(bar.height);
    const share = @as(f64, @floatFromInt(room)) / @as(f64, @floatFromInt(all));
    const tall = @min(high, @max(@as(f64, @floatFromInt(least)), high * share));
    const down = @min(@as(f64, @floatFromInt(before)) / @as(f64, @floatFromInt(all - room)), 1);
    return .{ .x = bar.x, .y = bar.y + @as(i32, @intFromFloat((high - tall) * down)), .width = bar.width, .height = @intFromFloat(tall) };
}

/// Clears `bar` and draws its `part`, brighter while the mouse holds it.
pub fn draw(canvas: *Canvas, bar: Box, part: Box, held: bool) void {
    canvas.fill(bar, theme.panel);
    canvas.fill(part, if (held) theme.faint else theme.edge);
}
