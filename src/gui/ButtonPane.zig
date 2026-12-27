//! Draws the button box, with the system's buttons in a column at its
//! right and a row below that turns through the levels, and says which button
//! is where.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const ButtonBox = @import("../show/ButtonBox.zig");
const Player = @import("../show/Player.zig");
const system_buttons = @import("../show/system_buttons.zig");
const System = system_buttons.System;

const ButtonPane = @This();

const across = 4;
const down = ButtonBox.count / across;
/// The system's column stands this many gaps from the box.
const apart = 2;

pub const Button = union(enum) { box: u8, system: System, previous, next };

box: Box,
gap: i32,
head: Canvas.Font,
face: Canvas.Font,
system_face: Canvas.Font,

pub fn init(canvas: *Canvas, box: Box, head: Canvas.Font, gap: i32) Canvas.Error!ButtonPane {
    var pane: ButtonPane = .{ .box = box, .gap = gap, .head = head, .face = undefined, .system_face = undefined };
    const cell = pane.cellOf(1);
    pane.face = try canvas.newFont(sizeFor(cell, gap, ButtonBox.label_columns, ButtonBox.label_rows), true);
    errdefer pane.face.deinit();
    pane.system_face = try canvas.newFont(sizeFor(cell, gap, system_buttons.label_columns, system_buttons.label_rows), true);
    return pane;
}

/// The largest font that fits so much text; a character is about half as
/// wide as tall.
fn sizeFor(cell: Box, gap: i32, columns: i32, rows: i32) i32 {
    const by_width = @divTrunc((cell.width - gap) * 20, columns * 11);
    return @min(by_width, @divTrunc(cell.height - gap, rows));
}

pub fn deinit(pane: ButtonPane) void {
    pane.face.deinit();
    pane.system_face.deinit();
}

fn cellOf(pane: *const ButtonPane, number: u8) Box {
    const index: i32 = number - 1;
    return pane.cellAt(@mod(index, across), @divTrunc(index, across));
}

fn systemCellOf(pane: *const ButtonPane, button: System) Box {
    var cell = pane.cellAt(across, @backingInt(button));
    cell.x += pane.gap * (apart - 1);
    return cell;
}

fn turnHeight(pane: *const ButtonPane) i32 {
    return pane.head.height + pane.gap;
}

/// In the row that turns through the levels: below some of the box's columns.
fn turnCell(pane: *const ButtonPane, first: i32, last: i32) Box {
    const left = pane.cellAt(first, down - 1);
    return .{
        .x = left.x,
        .y = left.bottom() + pane.gap,
        .width = pane.cellAt(last, down - 1).right() - left.x,
        .height = pane.turnHeight(),
    };
}

const turns = [_]struct { button: ?Button, first: i32, last: i32 }{
    .{ .button = .previous, .first = 0, .last = 0 },
    // Tells the level; no button.
    .{ .button = null, .first = 1, .last = across - 2 },
    .{ .button = .next, .first = across - 1, .last = across - 1 },
};

fn cellAt(pane: *const ButtonPane, column: i32, row: i32) Box {
    const top = pane.box.y + pane.gap;
    const width = @divTrunc(pane.box.width - pane.gap * (across + 1 + apart), across + 1);
    const height = @divTrunc(pane.box.bottom() - top - pane.turnHeight() - pane.gap * (down + 1), down);
    return .{
        .x = pane.box.x + pane.gap + column * (width + pane.gap),
        .y = top + row * (height + pane.gap),
        .width = @max(width, 0),
        .height = @max(height, 0),
    };
}

pub fn at(pane: *const ButtonPane, x: i32, y: i32) ?Button {
    for (1..ButtonBox.count + 1) |number| {
        if (pane.cellOf(@intCast(number)).holds(x, y)) return .{ .box = @intCast(number) };
    }
    for (std.enums.values(System)) |button| {
        if (pane.systemCellOf(button).holds(x, y)) return .{ .system = button };
    }
    for (turns) |turn| if (pane.turnCell(turn.first, turn.last).holds(x, y)) return turn.button;
    return null;
}

pub fn draw(pane: *const ButtonPane, canvas: *Canvas, player: *const Player, pressed: ?Button) void {
    const buttons = &player.box;
    const held: ?u8 = if (pressed) |it| if (it == .box) it.box else null else null;
    const held_system: ?System = if (pressed) |it| if (it == .system) it.system else null else null;
    canvas.fill(pane.box, theme.panel);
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
        const lamp: Canvas.Color = if (held == number)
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
    for (std.enums.values(System)) |button| {
        // The others show at once what the press did.
        const lit = button.lit(player) or (button == .stop and held_system == button);
        const lamp: Canvas.Color = if (lit) theme.system_lamp else theme.system_dark;
        const ink: Canvas.Color = if (lit) theme.on_system_lamp else theme.on_system_dark;
        const cell = pane.systemCellOf(button);
        canvas.fill(cell, lamp);
        write(canvas, pane.system_face, cell, ink, button.label(player));
    }
    for (turns) |turn| {
        const cell = pane.turnCell(turn.first, turn.last);
        const button = turn.button orelse {
            var buffer: [32]u8 = undefined;
            const level = std.mem.print(&buffer, "LEVEL {d} OF {d}", .{ buttons.level, buttons.levels() }) catch "";
            write(canvas, pane.head, cell, theme.text, level);
            continue;
        };
        const down_now = if (pressed) |it| std.meta.eql(it, button) else false;
        canvas.fill(cell, if (down_now) theme.lamp_pressed else theme.lamp);
        write(canvas, pane.head, cell, theme.on_lamp, if (button == .previous) "<" else ">");
    }
}

/// Lines of text in the middle of a cell.
fn write(canvas: *Canvas, face: Canvas.Font, cell: Box, ink: Canvas.Color, text: []const u8) void {
    const rows: i32 = @intCast(std.mem.countScalar(u8, text, '\n') + 1);
    var y = cell.y + @divTrunc(cell.height - rows * face.height, 2);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| : (y += face.height) {
        const width = @as(i32, @intCast(line.len)) * face.width;
        canvas.text(face, cell.x + @divTrunc(cell.width - width, 2), y, cell, ink, line);
    }
}
