//! Draws the button box and says which button is where.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const ButtonBox = @import("../show/ButtonBox.zig");

const ButtonPane = @This();

const across = 4;
const down = ButtonBox.count / across;

box: Box,
gap: i32,
head: Canvas.Font,
face: Canvas.Font,

pub fn init(canvas: *Canvas, box: Box, head: Canvas.Font, gap: i32) Canvas.Error!ButtonPane {
    var pane: ButtonPane = .{ .box = box, .gap = gap, .head = head, .face = undefined };
    const cell = pane.cellOf(1);
    // As large as three rows of six characters fit; a character is
    // about half as wide as tall.
    const by_width = @divTrunc((cell.width - 2 * gap) * 20, ButtonBox.label_columns * 11);
    const by_height = @divTrunc(cell.height - gap, ButtonBox.label_rows);
    pane.face = try canvas.newFont(@min(by_width, by_height), true);
    return pane;
}

pub fn deinit(pane: ButtonPane) void {
    pane.face.deinit();
}

fn cellOf(pane: *const ButtonPane, number: u8) Box {
    const top = pane.box.y + pane.head.height + 2 * pane.gap;
    const index: i32 = number - 1;
    const width = @divTrunc(pane.box.width - pane.gap * (across + 1), across);
    const height = @divTrunc(pane.box.bottom() - top - pane.gap * down, down);
    return .{
        .x = pane.box.x + pane.gap + @mod(index, across) * (width + pane.gap),
        .y = top + @divTrunc(index, across) * (height + pane.gap),
        .width = @max(width, 0),
        .height = @max(height, 0),
    };
}

pub fn at(pane: *const ButtonPane, x: i32, y: i32) ?u8 {
    for (1..ButtonBox.count + 1) |number| {
        if (pane.cellOf(@intCast(number)).holds(x, y)) return @intCast(number);
    }
    return null;
}

pub fn draw(pane: *const ButtonPane, canvas: *Canvas, buttons: *const ButtonBox, pressed: ?u8) void {
    canvas.fill(pane.box, theme.panel);
    var buffer: [64]u8 = undefined;
    const level = std.mem.print(&buffer, "BUTTONS  level {d} of {d}", .{ buttons.level, buttons.levels() }) catch "";
    canvas.text(pane.head, pane.box.x + pane.gap, pane.box.y + pane.gap, pane.box, theme.faint, level);
    for (1..ButtonBox.count + 1) |i| {
        const number: u8 = @intCast(i);
        const cell = pane.cellOf(number);
        const last = number == ButtonBox.count;
        var level_label: [ButtonBox.label_columns * ButtonBox.label_rows]u8 = undefined;
        const button: ButtonBox.Button = if (last)
            .{ .label = std.mem.print(&level_label, "LEVEL       {d: ^6}", .{buttons.level}) catch "LEVEL" }
        else
            buttons.get(number);
        const used = last or button.label.len > 0 or button.job != .none;
        const lamp: Canvas.Color = if (pressed == number)
            theme.lamp_pressed
        else if (!used)
            theme.lamp_empty
        else if (buttons.on or last) theme.lamp else theme.lamp_dim;
        canvas.fill(cell, lamp);
        const left = cell.x + @divTrunc(cell.width - ButtonBox.label_columns * pane.face.width, 2);
        const top = cell.y + @divTrunc(cell.height - ButtonBox.label_rows * pane.face.height, 2);
        for (0..ButtonBox.label_rows) |row| {
            canvas.text(pane.face, left, top + @as(i32, @intCast(row)) * pane.face.height, cell, theme.on_lamp, button.row(row));
        }
    }
}
