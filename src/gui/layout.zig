//! Where the panes are. Left: the dome, with the messages below. Right: the
//! theater view, beside it the buttons above the dials, and the command
//! window below all of these, with the inspector at its left. The status bar
//! is at the bottom. The buttons and the dials keep their size.
const Box = @import("Box.zig");
const layout_constants = @import("../constants/layout.zig");

pub const Layout = struct { dome: Box, messages: Box, theater: Box, buttons: Box, dials: Box, inspector: Box, console: Box, status: Box };

pub fn of(width: u32, height: u32, scale: f64) Layout {
    const w: f64 = @floatFromInt(width);
    const h: f64 = @floatFromInt(height);
    const dome: i32 = @intFromFloat(@max(16, @min(h * layout_constants.dome_share, w * layout_constants.dome_max_share)));
    const right: i32 = @intCast(width);
    const window_height: i32 = @intCast(height);
    const bottom = @max(window_height - @as(i32, @intFromFloat(@round(layout_constants.status_height * scale))), 0);
    const right_width = @max(right - dome, 0);
    const box = @min(@as(i32, @intFromFloat(layout_constants.controls_width * scale)), right_width);
    const controls = (layout_constants.buttons_height + layout_constants.dials_height) * scale;
    const middle: i32 = @intFromFloat(@min(@max(h * layout_constants.middle_share, controls), h * layout_constants.middle_max_share));
    const dials: i32 = @intFromFloat(@min(layout_constants.dials_height * scale, @as(f64, @floatFromInt(middle)) * layout_constants.dials_height / (layout_constants.buttons_height + layout_constants.dials_height)));
    const min_inspector: i32 = @intFromFloat(layout_constants.inspector_min_width * scale);
    const inspector = @min(@max(@as(i32, @intFromFloat(@as(f64, @floatFromInt(right_width)) * layout_constants.inspector_share)), min_inspector), @divTrunc(right_width, 2));
    return .{
        .dome = .{ .width = dome, .height = dome },
        .messages = .{ .y = dome, .width = dome, .height = @max(bottom - dome, 0) },
        .theater = .{ .x = dome, .width = right_width - box, .height = middle },
        .buttons = .{ .x = right - box, .width = box, .height = middle - dials },
        .dials = .{ .x = right - box, .y = middle - dials, .width = box, .height = dials },
        .inspector = .{ .x = dome, .y = middle, .width = inspector, .height = bottom - middle },
        .console = .{ .x = dome + inspector, .y = middle, .width = right_width - inspector, .height = bottom - middle },
        .status = .{ .y = bottom, .width = right, .height = window_height - bottom },
    };
}

/// The largest square in the middle of the window.
pub fn square(width: u32, height: u32) Box {
    const side = @min(width, height);
    return .{ .x = @intCast((width - side) / 2), .y = @intCast((height - side) / 2), .width = @intCast(side), .height = @intCast(side) };
}
