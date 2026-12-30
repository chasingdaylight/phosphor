//! Where the panes are. Left: the dome, with the messages below. Right: the
//! theater view, beside it the buttons above the dials, and the command
//! window below all of these, with the inspector at its left. The status bar
//! is at the bottom. The buttons and the dials keep their size.
const Box = @import("Box.zig");
const share = @import("../constants/layout.zig");

pub const Layout = struct { dome: Box, messages: Box, theater: Box, buttons: Box, dials: Box, inspector: Box, console: Box, status: Box };

pub fn of(width: u32, height: u32, scale: f64) Layout {
    const w: f64 = @floatFromInt(width);
    const h: f64 = @floatFromInt(height);
    const dome: i32 = @intFromFloat(@max(16, @min(h * share.dome_share, w * share.dome_max_share)));
    const right: i32 = @intCast(width);
    const whole: i32 = @intCast(height);
    const bottom = @max(whole - @as(i32, @intFromFloat(@round(share.status_height * scale))), 0);
    const rest = @max(right - dome, 0);
    const box = @min(@as(i32, @intFromFloat(share.controls_width * scale)), rest);
    const controls = (share.buttons_height + share.dials_height) * scale;
    const middle: i32 = @intFromFloat(@min(@max(h * share.middle_share, controls), h * share.middle_max_share));
    const dials: i32 = @intFromFloat(@min(share.dials_height * scale, @as(f64, @floatFromInt(middle)) * share.dials_height / (share.buttons_height + share.dials_height)));
    const least: i32 = @intFromFloat(share.inspector_min_width * scale);
    const inspector = @min(@max(@as(i32, @intFromFloat(@as(f64, @floatFromInt(rest)) * share.inspector_share)), least), @divTrunc(rest, 2));
    return .{
        .dome = .{ .width = dome, .height = dome },
        .messages = .{ .y = dome, .width = dome, .height = @max(bottom - dome, 0) },
        .theater = .{ .x = dome, .width = rest - box, .height = middle },
        .buttons = .{ .x = right - box, .width = box, .height = middle - dials },
        .dials = .{ .x = right - box, .y = middle - dials, .width = box, .height = dials },
        .inspector = .{ .x = dome, .y = middle, .width = inspector, .height = bottom - middle },
        .console = .{ .x = dome + inspector, .y = middle, .width = rest - inspector, .height = bottom - middle },
        .status = .{ .y = bottom, .width = right, .height = whole - bottom },
    };
}

/// The largest square in the middle of the window.
pub fn square(width: u32, height: u32) Box {
    const side = @min(width, height);
    return .{ .x = @intCast((width - side) / 2), .y = @intCast((height - side) / 2), .width = @intCast(side), .height = @intCast(side) };
}
