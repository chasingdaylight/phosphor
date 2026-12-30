//! Moves the visitor of a theater view with the mouse and the keys. Points
//! are in pixels from the top left of the picture.
const longest_walk = @import("../constants/frames.zig").longest_walk;
const zoom_key_rate = @import("../constants/theater.zig").zoom_key_rate;
const Theater = @import("Theater.zig");

const Steering = @This();

/// Pixels the mouse may move during a click.
const click_slack = 4;

/// The mouse button, while it is down.
drag: ?struct { x: i32, y: i32, far: i32 = 0 } = null,

pub fn press(steering: *Steering, x: i32, y: i32) void {
    steering.drag = .{ .x = x, .y = y };
}

/// `height` is that of the picture.
pub fn move(steering: *Steering, theater: *Theater, x: i32, y: i32, height: i32) void {
    const drag = if (steering.drag) |*it| it else return;
    const dx = x - drag.x;
    const dy = y - drag.y;
    drag.* = .{ .x = x, .y = y, .far = drag.far + @as(i32, @intCast(@abs(dx) + @abs(dy))) };
    const high: f64 = @floatFromInt(height);
    theater.look(@as(f64, @floatFromInt(dx)) / high, @as(f64, @floatFromInt(dy)) / high);
}

/// A press that did not turn the view is a click.
pub fn release(steering: *Steering, theater: *Theater, width: i32, height: i32) void {
    const drag = steering.drag orelse return;
    steering.drag = null;
    if (drag.far > click_slack) return;
    const wide: f64 = @floatFromInt(width);
    const high: f64 = @floatFromInt(height);
    const x = (@as(f64, @floatFromInt(drag.x)) + 0.5) / wide * 2 - 1;
    const y = 1 - (@as(f64, @floatFromInt(drag.y)) + 0.5) / high * 2;
    _ = theater.click(x, y, wide / high);
}

/// Walks and zooms with the keys that are `held`, by system code.
pub fn walk(theater: *Theater, held: *const [256]bool, seconds: f64) void {
    const time = @min(seconds, longest_walk);
    theater.walk(time, axis(held['W'], held['S']), axis(held['D'], held['A']), axis(held['E'], held['Q']));
    theater.zoom(axis(held['Z'], held['C']) * zoom_key_rate * time);
}

fn axis(more: bool, less: bool) f64 {
    return @as(f64, @floatFromInt(@intFromBool(more))) - @as(f64, @floatFromInt(@intFromBool(less)));
}
