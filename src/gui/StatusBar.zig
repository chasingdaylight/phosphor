//! The line below the audience's view in the full screen: the pictures per
//! second, the latest message, and what the keys and the mouse do.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Player = @import("../show/Player.zig");
const theme = @import("theme.zig");

const StatusBar = @This();

const keys = "drag to look, click to sit or stand, W A S D walk, E Q up and down, wheel zooms, Backspace resets, Tab dome, Esc back";

box: Box,
font: Canvas.Font,
gap: i32,

pub fn draw(bar: *const StatusBar, canvas: *Canvas, player: *const Player, rate: f64) void {
    canvas.fill(bar.box, theme.background);
    const font = bar.font;
    const y = bar.box.y + @divTrunc(bar.box.height - font.height, 2);
    var buffer: [32]u8 = undefined;
    // Of one width, so that what follows stays in place.
    const speed = std.mem.print(&buffer, "{d:>3.0} fps", .{rate}) catch "";
    const left = bar.box.x + bar.gap;
    canvas.text(font, left, y, bar.box, theme.phosphor, speed);
    const start = left + (@as(i32, @intCast(speed.len)) + 2) * font.width;
    const end = @max(start, bar.box.right() - bar.gap - @as(i32, keys.len) * font.width);
    canvas.text(font, end, y, bar.box, theme.faint, keys);
    const messages = player.messages.items;
    if (messages.len == 0) return;
    const latest = messages[messages.len - 1];
    const room: Box = .{ .x = start, .y = bar.box.y, .width = @max(0, end - 2 * font.width - start), .height = bar.box.height };
    canvas.text(font, start, y, room, if (latest.kind == .problem) theme.problem else theme.text, lastLine(latest.text));
}

pub fn lastLine(text: []const u8) []const u8 {
    const whole = std.mem.trimEnd(u8, text, " \t\r\n");
    return if (std.mem.findScalarLast(u8, whole, '\n')) |at| whole[at + 1 ..] else whole;
}
