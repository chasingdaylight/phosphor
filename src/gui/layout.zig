//! Where the panes are. Left: the dome, with the messages below. Right: the
//! audience view, beside it the buttons above the dials, and the command
//! window below all of these. The status bar is at the bottom. The buttons and the
//! dials keep their size.
const std = @import("std");
const Box = @import("Box.zig");
const share = @import("../constants/layout.zig");

pub const Layout = struct { dome: Box, messages: Box, audience: Box, buttons: Box, dials: Box, console: Box, status: Box };

pub fn of(width: u32, height: u32, scale: f64) Layout {
    const w: f64 = @floatFromInt(width);
    const h: f64 = @floatFromInt(height);
    const dome: i32 = @intFromFloat(@max(16, @min(h * share.dome_share, w * share.dome_most)));
    const right: i32 = @intCast(width);
    const whole: i32 = @intCast(height);
    const bottom = @max(whole - @as(i32, @intFromFloat(@round(share.status_height * scale))), 0);
    const rest = @max(right - dome, 0);
    const box = @min(@as(i32, @intFromFloat(share.controls_width * scale)), rest);
    const controls = (share.buttons_height + share.dials_height) * scale;
    const middle: i32 = @intFromFloat(@min(@max(h * share.middle_share, controls), h * share.middle_most));
    const dials: i32 = @intFromFloat(@min(share.dials_height * scale, @as(f64, @floatFromInt(middle)) * share.dials_height / (share.buttons_height + share.dials_height)));
    return .{
        .dome = .{ .width = dome, .height = dome },
        .messages = .{ .y = dome, .width = dome, .height = @max(bottom - dome, 0) },
        .audience = .{ .x = dome, .width = rest - box, .height = middle },
        .buttons = .{ .x = right - box, .width = box, .height = middle - dials },
        .dials = .{ .x = right - box, .y = middle - dials, .width = box, .height = dials },
        .console = .{ .x = dome, .y = middle, .width = rest, .height = bottom - middle },
        .status = .{ .y = bottom, .width = right, .height = whole - bottom },
    };
}

/// The largest square in the middle of the window.
pub fn square(width: u32, height: u32) Box {
    const side = @min(width, height);
    return .{ .x = @intCast((width - side) / 2), .y = @intCast((height - side) / 2), .width = @intCast(side), .height = @intCast(side) };
}

test "layout: the panes cover the window without overlap" {
    const all = of(1920, 1200, 1);
    try std.testing.expectEqual(@as(i32, 900), all.dome.width);
    try std.testing.expectEqual(all.dome.width, all.messages.width);
    try std.testing.expectEqual(@as(i32, 1200), all.status.bottom());
    try std.testing.expectEqual(all.status.y, all.messages.bottom());
    try std.testing.expectEqual(all.status.y, all.console.bottom());
    try std.testing.expectEqual(@as(i32, 1920), all.console.right());
    try std.testing.expectEqual(@as(i32, 600), all.console.y);
    try std.testing.expectEqual(all.audience.bottom(), all.console.y);
    try std.testing.expectEqual(all.audience.right(), all.buttons.x);
    try std.testing.expectEqual(all.buttons.bottom(), all.dials.y);
    try std.testing.expectEqual(all.dials.bottom(), all.console.y);
    try std.testing.expectEqual(@as(i32, 480), of(800, 1000, 1).dome.width);
}

test "layout: the buttons and the dials keep their size down to the smallest window" {
    for ([_]f64{ 1, 1.5 }) |scale| for ([_][2]f64{ .{ share.least_width, share.least_height }, .{ 1600, 860 }, .{ 1920, 1000 } }) |size| {
        const all = of(@intFromFloat(size[0] * scale), @intFromFloat(size[1] * scale), scale);
        try std.testing.expectEqual(@as(i32, @intFromFloat(share.controls_width * scale)), all.buttons.width);
        try std.testing.expectEqual(@as(i32, @intFromFloat(share.buttons_height * scale)), all.buttons.height);
        try std.testing.expectEqual(@as(i32, @intFromFloat(share.dials_height * scale)), all.dials.height);
        try std.testing.expect(all.audience.width > 0 and all.console.height > 0);
    };
}
