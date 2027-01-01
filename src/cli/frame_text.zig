//! Writes a line of a label into a frame, in the monospace font of the window.
//! Only where the window exists.
const std = @import("std");
const Canvas = @import("../gui/Canvas.zig");

/// Pixels of a character in a font whose lines are `height` pixels tall; null
/// if the system gives no font.
pub fn cellWidth(height: f32) ?f32 {
    var canvas = Canvas.init(1, 1) catch return null;
    defer canvas.deinit();
    const font = canvas.newFont(@intFromFloat(height), false) catch return null;
    defer font.deinit();
    return @floatFromInt(font.width);
}

/// `pixels` has four bytes per pixel of a square picture, row by row from the
/// top: blue, green, red, and one unused. `left` and `top` are those of the
/// line. What is beyond the picture is left out. Only brightens: `gray` is 0
/// to 255. Writes nothing if the system gives no font.
pub fn write(pixels: []u8, side: usize, left: f32, top: f32, height: f32, gray: u8, text: []const u8) void {
    if (text.len == 0) return;
    var measure = Canvas.init(1, 1) catch return;
    defer measure.deinit();
    const font = measure.newFont(@intFromFloat(height), false) catch return;
    defer font.deinit();
    var canvas = Canvas.init(@intCast(font.width * @as(i32, @intCast(text.len))), @intCast(font.height)) catch return;
    defer canvas.deinit();
    canvas.fill(canvas.bounds(), 0);
    canvas.text(font, 0, 0, canvas.bounds(), 0xffffff, text);
    canvas.sync();
    const x: usize = @intFromFloat(@max(left, 0));
    const y: usize = @intFromFloat(@max(top, 0));
    for (0..canvas.height) |row| {
        if (y + row >= side) break;
        for (canvas.row(@intCast(row)), 0..) |color, column| {
            if (x + column >= side) break;
            // The mean of the three colors that the system smooths with.
            const light = ((color & 0xff) + ((color >> 8) & 0xff) + ((color >> 16) & 0xff)) / 3;
            const value: u8 = @intCast(light * gray / 255);
            for (pixels[4 * ((y + row) * side + x + column) ..][0..3]) |*part| part.* = @max(part.*, value);
        }
    }
}
