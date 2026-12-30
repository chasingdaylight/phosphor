//! Small parts of a pane, drawn on a canvas: boxes with words, such as
//! buttons, lamps, and value boxes; choices; check boxes; and sliders.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const ValueField = @import("ValueField.zig");
const menu_arrow = @import("menu_arrow.zig");
const theme = @import("theme.zig");
const sizes = @import("../constants/widgets.zig");

/// Where the words are across a box.
pub const Side = enum { middle, left, right };

/// How a box with words looks; a button unless told otherwise.
pub const Look = struct {
    /// Null leaves what is there.
    fill: ?Canvas.Color = theme.background,
    /// Null for no outline.
    edge: ?Canvas.Color = theme.edge,
    color: Canvas.Color = theme.text,
    side: Side = .middle,
    /// Between the sides of the box and words at a side.
    inset: i32 = 0,
};

/// A button that is on.
pub const lit: Look = .{ .edge = theme.phosphor, .color = theme.phosphor };

/// Between the side of a value box, a choice, or a row of a list and its
/// text.
pub fn pad(font: Canvas.Font) i32 {
    return @intFromFloat(sizes.text_inset * @as(f64, @floatFromInt(font.width)));
}

/// The width of a button with these words.
pub fn buttonWidth(font: Canvas.Font, words: []const u8) i32 {
    return @as(i32, @intCast(words.len + 2)) * font.width;
}

/// The top of a line of text in the middle of the height of a box.
pub fn textTop(font: Canvas.Font, box: Box) i32 {
    return box.y + @divTrunc(box.height - font.height, 2);
}

/// The room for a line of text in a box, `inset` from its sides.
pub fn textRoom(font: Canvas.Font, box: Box, inset: i32) Box {
    return .{ .x = box.x + inset, .y = textTop(font, box), .width = @max(0, box.width - 2 * inset), .height = font.height };
}

/// A box with words in its middle, or at a side. A line feed begins
/// another line.
pub fn textBox(canvas: *Canvas, font: Canvas.Font, box: Box, words: []const u8, look: Look) void {
    if (look.fill) |color| canvas.fill(box, color);
    if (look.edge) |color| canvas.outline(box, color);
    const rows: i32 = @intCast(std.mem.countScalar(u8, words, '\n') + 1);
    var y = box.y + @divTrunc(box.height - rows * font.height, 2);
    const clip = box.clipped(box.x + look.inset, box.right() - look.inset);
    var lines = std.mem.splitScalar(u8, words, '\n');
    while (lines.next()) |line| : (y += font.height) {
        const width = @as(i32, @intCast(line.len)) * font.width;
        const x = switch (look.side) {
            .middle => box.x + @divTrunc(box.width - width, 2),
            .left => box.x + look.inset,
            .right => box.right() - look.inset - width,
        };
        canvas.text(font, x, y, clip, look.color, line);
    }
}

/// A box that opens a menu: the words `pad` from the left, whatever the
/// look says, and an arrow as far from the right. Long words end at the
/// arrow.
pub fn choice(canvas: *Canvas, font: Canvas.Font, box: Box, words: []const u8, look: Look) void {
    if (look.fill) |color| canvas.fill(box, color);
    canvas.text(font, box.x + pad(font), textTop(font, box), choiceRoom(font, box), look.color, words);
    menu_arrow.draw(canvas, box, box.right() - pad(font), font.height);
    if (look.edge) |color| canvas.outline(box, color);
}

/// The part of a choice that shows its words.
pub fn choiceRoom(font: Canvas.Font, box: Box) Box {
    const inset = pad(font);
    return box.clipped(box.x + inset, box.right() - inset - menu_arrow.width(font.height));
}

/// The room for the text of a value box.
pub fn valueRoom(font: Canvas.Font, box: Box) Box {
    return textRoom(font, box, pad(font));
}

/// A value box while its value is typed; `good` is false while the text is
/// no value. The outline is last: in a low box, the field reaches over it.
pub fn editBox(canvas: *Canvas, font: Canvas.Font, box: Box, field: *ValueField, good: bool, cursor_on: bool) void {
    const color: Canvas.Color = if (good) theme.phosphor else theme.problem;
    canvas.fill(box, theme.background);
    field.draw(canvas, font, valueRoom(font, box), color, cursor_on);
    canvas.outline(box, color);
}

/// The square of a check box in a row.
pub fn checkSquare(font: Canvas.Font, row: Box) Box {
    const side = font.height - 4;
    return .{ .x = row.x, .y = row.y + @divTrunc(row.height - side, 2), .width = side, .height = side };
}

pub fn check(canvas: *Canvas, font: Canvas.Font, row: Box, words: []const u8, on: bool, color: Canvas.Color) void {
    const square = checkSquare(font, row);
    textBox(canvas, font, square, "", .{});
    if (on) canvas.fill(square.inset(3), theme.phosphor);
    canvas.text(font, square.right() + font.width, textTop(font, row), row, color, words);
}

/// A slider: a thin line across `track`, lit as far as `share`, 0 to 1, and
/// a knob there.
pub fn slider(canvas: *Canvas, font: Canvas.Font, track: Box, share: f64) void {
    const thin = @max(@divTrunc(track.height, 6), 2);
    const line: Box = .{ .x = track.x, .y = track.y + @divTrunc(track.height - thin, 2), .width = track.width, .height = thin };
    const done: i32 = @intFromFloat(share * @as(f64, @floatFromInt(track.width)));
    canvas.fill(line, theme.edge);
    canvas.fill(.{ .x = line.x, .y = line.y, .width = done, .height = thin }, theme.progress);
    const knob = @max(@divTrunc(font.width, 2), 3);
    canvas.fill(.{ .x = track.x + done - knob, .y = track.y, .width = 2 * knob, .height = track.height }, theme.text);
}

/// How far along a slider a place across the canvas is, 0 to 1.
pub fn sliderShare(track: Box, x: i32) f64 {
    return std.math.clamp(@as(f64, @floatFromInt(x - track.x)) / @as(f64, @floatFromInt(@max(track.width, 1))), 0, 1);
}
