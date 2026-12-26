//! Where the panes are: the dome at the top left with the messages
//! below it; at the top right the audience's view, the button box and
//! the room's settings; the command window below those.
const std = @import("std");
const Box = @import("Box.zig");

pub const Layout = struct { dome: Box, messages: Box, audience: Box, buttons: Box, room: Box, console: Box };

/// Of the window's height.
const dome_share = 0.75;
/// Of the window's width, so that a narrow window keeps its right side.
const dome_most = 0.6;
/// The button box, before scaling, and the most of the right side it
/// may take.
const buttons_width = 344;
const buttons_height = 330;
const buttons_least = 200;
/// Wanted for the settings below it.
const room_height = 200;
const buttons_most = 0.45;

pub fn of(width: u32, height: u32, scale: f64) Layout {
    const w: f64 = @floatFromInt(width);
    const h: f64 = @floatFromInt(height);
    const dome: i32 = @intFromFloat(@max(16, @min(h * dome_share, w * dome_most)));
    const right: i32 = @intCast(width);
    const bottom: i32 = @intCast(height);
    const middle = @divTrunc(bottom, 2);
    const rest = @max(right - dome, 0);
    const box: i32 = @intFromFloat(@min(buttons_width * scale, @as(f64, @floatFromInt(rest)) * buttons_most));
    const spare = @as(f64, @floatFromInt(middle)) - room_height * scale;
    const tall: i32 = @min(@as(i32, @intFromFloat(std.math.clamp(spare, buttons_least * scale, buttons_height * scale))), middle);
    return .{
        .dome = .{ .width = dome, .height = dome },
        .messages = .{ .y = dome, .width = dome, .height = @max(bottom - dome, 0) },
        .audience = .{ .x = dome, .width = rest - box, .height = middle },
        .buttons = .{ .x = right - box, .width = box, .height = tall },
        .room = .{ .x = right - box, .y = tall, .width = box, .height = middle - tall },
        .console = .{ .x = dome, .y = middle, .width = rest, .height = bottom - middle },
    };
}

/// The largest square in the middle of the window.
pub fn square(width: u32, height: u32) Box {
    const side = @min(width, height);
    return .{ .x = @intCast((width - side) / 2), .y = @intCast((height - side) / 2), .width = @intCast(side), .height = @intCast(side) };
}

test "layout: the panes cover the window without overlap" {
    const all = of(1920, 1000, 1);
    try std.testing.expectEqual(@as(i32, 750), all.dome.width);
    try std.testing.expectEqual(all.dome.width, all.messages.width);
    try std.testing.expectEqual(@as(i32, 1000), all.messages.bottom());
    try std.testing.expectEqual(@as(i32, 1920), all.console.right());
    try std.testing.expectEqual(all.audience.bottom(), all.console.y);
    try std.testing.expectEqual(all.audience.right(), all.buttons.x);
    try std.testing.expectEqual(all.buttons.bottom(), all.room.y);
    try std.testing.expectEqual(all.room.bottom(), all.console.y);
    try std.testing.expectEqual(@as(i32, 480), of(800, 1000, 1).dome.width);
}
