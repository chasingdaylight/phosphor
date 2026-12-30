//! The thin bar at the side of a pane that shows how far it is scrolled.
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");

/// The part of `bar` that stands for what shows: `visible` of `total`, with
/// `offset` ahead of it, in rows or pixels. It is `min_height` pixels high or
/// more. Null if all fits.
pub fn thumb(bar: Box, total: usize, visible: usize, offset: usize, min_height: i32) ?Box {
    if (total <= visible or bar.height <= 0) return null;
    const bar_height: f64 = @floatFromInt(bar.height);
    const fraction = @as(f64, @floatFromInt(visible)) / @as(f64, @floatFromInt(total));
    const thumb_height = @min(bar_height, @max(@as(f64, @floatFromInt(min_height)), bar_height * fraction));
    const position = @min(@as(f64, @floatFromInt(offset)) / @as(f64, @floatFromInt(total - visible)), 1);
    return .{ .x = bar.x, .y = bar.y + @as(i32, @intFromFloat((bar_height - thumb_height) * position)), .width = bar.width, .height = @intFromFloat(thumb_height) };
}

/// Clears `bar` and draws its `part`, brighter while the mouse holds it.
pub fn draw(canvas: *Canvas, bar: Box, part: Box, dragging: bool) void {
    canvas.fill(bar, theme.panel);
    canvas.fill(part, if (dragging) theme.faint else theme.edge);
}
