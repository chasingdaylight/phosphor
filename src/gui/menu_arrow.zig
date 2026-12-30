//! The small arrow that marks a box as a menu.
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");

fn sizeOf(line_height: i32) i32 {
    return @divTrunc(line_height, 4);
}

/// The width it takes beside text with lines of this height.
pub fn width(line_height: i32) i32 {
    return 3 * sizeOf(line_height);
}

/// Draws it so that it ends at `right`, in the middle of the height of
/// `box`.
pub fn draw(canvas: *Canvas, box: Box, right: i32, line_height: i32) void {
    const size = sizeOf(line_height);
    for (0..@intCast(size)) |row| {
        const line: i32 = @intCast(row);
        canvas.fill(.{ .x = right - 2 * size + line, .y = box.y + @divTrunc(box.height - size, 2) + line, .width = 2 * (size - line), .height = 1 }, theme.faint);
    }
}
