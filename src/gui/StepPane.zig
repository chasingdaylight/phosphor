//! The controls that step a paused show: two buttons, one picture backward
//! or forward, and beside them a jog wheel, one second of pictures per turn.
//! They are below the dome, in the middle of the title row of the messages,
//! and only there while the show stands paused.
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const knob = @import("knob.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const layout_constants = @import("../constants/layout.zig");
const drag_columns = @import("../constants/dials.zig").drag_columns;

const StepPane = @This();

const key_hint = "Alt+arrows; Up, Down: 1 s";
const key_hint_short = "Alt+arrows";

/// Both buttons.
box: Box,
wheel: Box,
/// Room for the keys, right of the wheel.
hint: Box,
font: Canvas.Font,
/// Between the buttons.
gap: i32,
visible: bool = false,
/// The button held down: true for the one that steps forward.
pressed: ?bool = null,
/// The wheel is dragged: where the mouse last was across.
drag_x: ?i32 = null,
/// Where the notch of the wheel is, in turns.
angle: f64 = 0,

/// `messages` is the pane below the dome, and `inset` the gap around its
/// text. The title, at the left of that row, stays free.
pub fn init(messages: Box, font: Canvas.Font, inset: i32, scale: f64) StepPane {
    const gap: i32 = @intFromFloat(@round(layout_constants.step_gap * scale));
    const width = @min(2 * @as(i32, @intFromFloat(@round(layout_constants.step_width * scale))) + gap, @divTrunc(messages.width, 2));
    // A little higher than the text, and clear of the line below.
    const height = @min(font.height + @divTrunc(inset, 2), messages.height);
    const box: Box = .{ .x = messages.x + @divTrunc(messages.width - width, 2), .y = messages.y + inset + @divTrunc(font.height - height, 2), .width = width, .height = height };
    // The wheel is as high as the row lets it be.
    const wheel_size = @min(font.height + inset, messages.height);
    const wheel: Box = .{ .x = box.right() + 2 * gap, .y = messages.y + @divTrunc(font.height + 2 * inset - wheel_size, 2), .width = wheel_size, .height = wheel_size };
    const left = wheel.right() + 2 * gap;
    return .{
        .box = box,
        .wheel = wheel,
        .hint = .{ .x = left, .y = messages.y + inset, .width = @max(0, messages.right() - inset - left), .height = font.height },
        .font = font,
        .gap = gap,
    };
}

pub fn buttonBox(pane: *const StepPane, forward: bool) Box {
    const width = @divTrunc(pane.box.width - pane.gap, 2);
    return .{ .x = if (forward) pane.box.right() - width else pane.box.x, .y = pane.box.y, .width = width, .height = pane.box.height };
}

/// The button at a point: true for the one that steps forward.
pub fn at(pane: *const StepPane, x: i32, y: i32) ?bool {
    if (!pane.visible) return null;
    for ([_]bool{ false, true }) |forward| {
        if (pane.buttonBox(forward).contains(x, y)) return forward;
    }
    return null;
}

pub fn onWheel(pane: *const StepPane, x: i32, y: i32) bool {
    return pane.visible and pane.wheel.contains(x, y);
}

/// The mouse button went down on the wheel.
pub fn grab(pane: *StepPane, x: i32) void {
    pane.drag_x = x;
}

/// The mouse moved sideways, also outside the wheel: how far that turned
/// it, clockwise to the right; null if the wheel is not dragged.
pub fn drag(pane: *StepPane, x: i32) ?f64 {
    const before = pane.drag_x orelse return null;
    pane.drag_x = x;
    return @as(f64, @floatFromInt(x - before)) / (drag_columns * @as(f64, @floatFromInt(pane.font.width)));
}

pub fn release(pane: *StepPane) void {
    pane.pressed = null;
    pane.drag_x = null;
}

pub fn draw(pane: *const StepPane, canvas: *Canvas) void {
    if (!pane.visible) return;
    for ([_]bool{ false, true }) |forward| {
        widgets.textBox(canvas, pane.font, pane.buttonBox(forward), if (forward) ">" else "<", .{ .fill = if (pane.pressed == forward) theme.lamp_pressed else theme.lamp, .edge = null, .color = theme.on_lamp });
    }
    knob.draw(canvas, pane.wheel, pane.angle, .{ .rim = theme.knob_rim, .face = theme.knob, .notch = theme.knob_notch });
    // The longest wording that fits.
    for ([_][]const u8{ key_hint, key_hint_short }) |hint| {
        if (@as(i32, @intCast(hint.len)) * pane.font.width > pane.hint.width) continue;
        return canvas.text(pane.font, pane.hint.x, pane.hint.y, pane.hint, theme.faint, hint);
    }
}
