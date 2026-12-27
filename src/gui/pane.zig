//! What the panes with text have in common.
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");

/// Clears a pane and draws the line above it; returns the room inside.
pub fn clear(canvas: *Canvas, box: Box, gap: i32) Box {
    canvas.fill(box, theme.background);
    canvas.fill(.{ .x = box.x, .y = box.y, .width = box.width, .height = 1 }, theme.edge);
    return box.inset(gap);
}
