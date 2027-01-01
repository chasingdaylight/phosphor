//! What the text panes have in common.
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");

/// Clears a pane, and draws the line above it and the bar behind its title,
/// which is one line of the font high; returns the room inside.
pub fn clear(canvas: *Canvas, box: Box, gap: i32, font: Canvas.Font) Box {
    canvas.fill(box, theme.background);
    canvas.fill(.{ .x = box.x, .y = box.y, .width = box.width, .height = gap + font.height + @divTrunc(gap, 2) }, theme.title_bar);
    canvas.fill(.{ .x = box.x, .y = box.y, .width = box.width, .height = 1 }, theme.edge);
    return box.inset(gap);
}
