//! Where the panes are: the dome at the top left with the messages
//! below it; at the top right the audience's view, the buttons and the
//! dials; the command window below those.
const std = @import("std");
const Box = @import("Box.zig");
const share = @import("../constants/layout.zig");

pub const Layout = struct { dome: Box, messages: Box, audience: Box, buttons: Box, dials: Box, console: Box };

pub fn of(width: u32, height: u32, scale: f64) Layout {
    const w: f64 = @floatFromInt(width);
    const h: f64 = @floatFromInt(height);
    const dome: i32 = @intFromFloat(@max(16, @min(h * share.dome_share, w * share.dome_most)));
    const right: i32 = @intCast(width);
    const bottom: i32 = @intCast(height);
    const middle = @divTrunc(bottom, 2);
    const rest = @max(right - dome, 0);
    const box: i32 = @intFromFloat(@min(share.buttons_width * scale, @as(f64, @floatFromInt(rest)) * share.buttons_most));
    const dials: i32 = @intFromFloat(@min(share.dials_height * scale, @as(f64, @floatFromInt(middle)) * share.dials_most));
    return .{
        .dome = .{ .width = dome, .height = dome },
        .messages = .{ .y = dome, .width = dome, .height = @max(bottom - dome, 0) },
        .audience = .{ .x = dome, .width = rest - box, .height = middle },
        .buttons = .{ .x = right - box, .width = box, .height = middle - dials },
        .dials = .{ .x = right - box, .y = middle - dials, .width = box, .height = dials },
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
    try std.testing.expectEqual(all.buttons.bottom(), all.dials.y);
    try std.testing.expectEqual(all.dials.bottom(), all.console.y);
    try std.testing.expectEqual(@as(i32, 480), of(800, 1000, 1).dome.width);
}
