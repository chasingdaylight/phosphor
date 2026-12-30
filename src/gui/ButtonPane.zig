//! Draws the button box, two columns at its right for the system, the renderer,
//! and the lights in the theater, and a row below for changing the level. Also
//! tells which button is where.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const RendererState = @import("renderer_button.zig").State;
const ButtonBox = @import("../show/ButtonBox.zig");
const Player = @import("../show/Player.zig");
const system_buttons = @import("../show/system_buttons.zig");
const room_buttons = @import("../show/room_buttons.zig");
const System = system_buttons.System;
const Room = room_buttons.Room;

const ButtonPane = @This();

const box_columns = 4;
const box_rows = ButtonBox.count / box_columns;
/// Gaps between them and the box.
const side_gaps = 2;

pub const Button = union(enum) { box: u8, renderer, room: Room, system: System, previous, next };

/// The buttons beside the box, by rows.
const side_buttons = [box_rows][2]Button{
    .{ .{ .system = .lens }, .{ .system = .beam } },
    .{ .{ .system = .stop }, .renderer },
    .{ .{ .system = .pause }, .{ .room = .house } },
    .{ .{ .room = .strobe }, .{ .room = .cove } },
};
const side_columns: i32 = side_buttons[0].len;

box: Box,
gap: i32,
title_font: Canvas.Font,
label_font: Canvas.Font,
side_label_font: Canvas.Font,

pub fn init(canvas: *Canvas, box: Box, title_font: Canvas.Font, gap: i32) Canvas.Error!ButtonPane {
    var pane: ButtonPane = .{ .box = box, .gap = gap, .title_font = title_font, .label_font = undefined, .side_label_font = undefined };
    const cell = pane.cellOf(1);
    pane.label_font = try canvas.newFont(sizeFor(cell, gap, ButtonBox.label_columns, ButtonBox.label_rows), true);
    errdefer pane.label_font.deinit();
    pane.side_label_font = try canvas.newFont(sizeFor(cell, gap, system_buttons.label_columns, system_buttons.label_rows), true);
    return pane;
}

/// The largest font that fits this much text; a character is about half as
/// wide as tall.
fn sizeFor(cell: Box, gap: i32, columns: i32, rows: i32) i32 {
    const usable_width = cell.width - @divTrunc(gap, 2);
    return @min(@divTrunc(usable_width * 20, columns * 11), @divTrunc(usable_width, rows));
}

pub fn deinit(pane: ButtonPane) void {
    pane.label_font.deinit();
    pane.side_label_font.deinit();
}

pub fn cellOf(pane: *const ButtonPane, number: u8) Box {
    const index: i32 = number - 1;
    return pane.cellAt(@mod(index, box_columns), @divTrunc(index, box_columns));
}

/// A cell in the columns beside the box.
pub fn sideCell(pane: *const ButtonPane, column: usize, row: usize) Box {
    var cell = pane.cellAt(box_columns + @as(i32, @intCast(column)), @intCast(row));
    cell.x += pane.gap * (side_gaps - 1);
    return cell;
}

fn levelRowHeight(pane: *const ButtonPane) i32 {
    return pane.title_font.height + pane.gap;
}

/// A cell in the level row, below columns `first` to `last` of the box.
pub fn levelCell(pane: *const ButtonPane, first: i32, last: i32) Box {
    const left = pane.cellAt(first, box_rows - 1);
    return .{
        .x = left.x,
        .y = left.bottom() + pane.gap,
        .width = pane.cellAt(last, box_rows - 1).right() - left.x,
        .height = pane.levelRowHeight(),
    };
}

const level_cells = [_]struct { button: ?Button, first: i32, last: i32 }{
    .{ .button = .previous, .first = 0, .last = 0 },
    // Shows the level; not a button.
    .{ .button = null, .first = 1, .last = box_columns - 2 },
    .{ .button = .next, .first = box_columns - 1, .last = box_columns - 1 },
};

/// Square, as on the Digistar panel, and centered in the pane, whose width
/// is set by the dials below.
pub fn cellAt(pane: *const ButtonPane, column: i32, row: i32) Box {
    const columns = box_columns + side_columns;
    const gaps = pane.gap * (columns + side_gaps - 2);
    const level_height = pane.levelRowHeight() + pane.gap * box_rows;
    const by_width = @divTrunc(pane.box.width - 2 * pane.gap - gaps, columns);
    const by_height = @divTrunc(pane.box.height - 2 * pane.gap - level_height, box_rows);
    const side = @max(@min(by_width, by_height), 0);
    return .{
        .x = pane.box.x + @divTrunc(pane.box.width - columns * side - gaps, 2) + column * (side + pane.gap),
        .y = pane.box.y + @divTrunc(pane.box.height - box_rows * side - level_height, 2) + row * (side + pane.gap),
        .width = side,
        .height = side,
    };
}

pub fn at(pane: *const ButtonPane, x: i32, y: i32) ?Button {
    for (1..ButtonBox.count + 1) |number| {
        if (pane.cellOf(@intCast(number)).contains(x, y)) return .{ .box = @intCast(number) };
    }
    for (side_buttons, 0..) |buttons, row| for (buttons, 0..) |button, column| {
        if (pane.sideCell(column, row).contains(x, y)) return button;
    };
    for (level_cells) |turn| if (pane.levelCell(turn.first, turn.last).contains(x, y)) return turn.button;
    return null;
}

pub fn draw(pane: *const ButtonPane, canvas: *Canvas, player: *const Player, renderer: RendererState, pressed: ?Button) void {
    const buttons = &player.box;
    const pressed_number: ?u8 = if (pressed) |it| if (it == .box) it.box else null else null;
    canvas.fill(pane.box, theme.panel);
    for (1..ButtonBox.count + 1) |i| {
        const number: u8 = @intCast(i);
        const cell = pane.cellOf(number);
        const last = number == ButtonBox.count;
        var level_label: [ButtonBox.label_columns * ButtonBox.label_rows]u8 = undefined;
        const button: ButtonBox.Button = if (last)
            .{ .label = std.mem.print(&level_label, "Level       {d: ^6}", .{buttons.level}) catch "Level" }
        else
            buttons.get(number);
        const used = last or button.label.len > 0 or button.job != .none;
        const lamp: Canvas.Color = if (pressed_number == number)
            theme.lamp_pressed
        else if (!used)
            theme.lamp_empty
        else if (buttons.on or last) theme.lamp else theme.lamp_dim;
        canvas.fill(cell, lamp);
        const left = cell.x + @divTrunc(cell.width - ButtonBox.label_columns * pane.label_font.width, 2);
        const top = cell.y + @divTrunc(cell.height - ButtonBox.label_rows * pane.label_font.height, 2);
        for (0..ButtonBox.label_rows) |row| {
            canvas.text(pane.label_font, left, top + @as(i32, @intCast(row)) * pane.label_font.height, cell, theme.on_lamp, button.row(row));
        }
    }
    for (side_buttons, 0..) |row_buttons, row| for (row_buttons, 0..) |button, column| {
        const cell = pane.sideCell(column, row);
        const is_pressed = if (pressed) |it| std.meta.eql(it, button) else false;
        // The other buttons show the effect of a press at once.
        switch (button) {
            .system => |it| pane.drawSideButton(canvas, cell, it.lit(player) or (it == .stop and is_pressed), if (it == .stop) theme.stop_lamps else theme.system_lamps, it.label(player)),
            .room => |it| {
                var space: room_buttons.Space = undefined;
                pane.drawSideButton(canvas, cell, it.lit(player) or (it == .strobe and is_pressed), theme.room_lamps, it.label(player, &space));
            },
            .renderer => pane.drawSideButton(canvas, cell, renderer.lit(), if (renderer.warns()) theme.warning_lamps else if (renderer == .forwards) theme.forward_lamps else theme.renderer_lamps, renderer.label()),
            .box, .previous, .next => unreachable,
        }
    };
    for (level_cells) |turn| {
        const cell = pane.levelCell(turn.first, turn.last);
        const button = turn.button orelse {
            var buffer: [32]u8 = undefined;
            const level = std.mem.print(&buffer, "Level {d} of {d}", .{ buttons.level, buttons.levels() }) catch "";
            const fits = @as(i32, @intCast(level.len)) * pane.title_font.width <= cell.width;
            widgets.textBox(canvas, pane.title_font, cell, if (fits) level else level[@min("Level ".len, level.len)..], .{ .fill = null, .edge = null });
            continue;
        };
        const is_pressed = if (pressed) |it| std.meta.eql(it, button) else false;
        widgets.textBox(canvas, pane.title_font, cell, if (button == .previous) "<" else ">", .{ .fill = if (is_pressed) theme.lamp_pressed else theme.lamp, .edge = null, .color = theme.on_lamp });
    }
}

fn drawSideButton(pane: *const ButtonPane, canvas: *Canvas, cell: Box, lit: bool, lamps: theme.Lamps, label: []const u8) void {
    widgets.textBox(canvas, pane.side_label_font, cell, label, .{ .fill = if (lit) lamps.lit else lamps.dark, .edge = null, .color = if (lit) lamps.on_lit else lamps.on_dark });
}
