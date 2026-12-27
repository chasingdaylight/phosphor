//! Draws the button box, two columns at its right for the renderer and the
//! system, and a row below for changing the level. Also tells which button
//! is where.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const renderer_buttons = @import("renderer_buttons.zig");
const ButtonBox = @import("../show/ButtonBox.zig");
const Player = @import("../show/Player.zig");
const system_buttons = @import("../show/system_buttons.zig");
const System = system_buttons.System;
const Renderer = renderer_buttons.Renderer;

const ButtonPane = @This();

const across = 4;
const down = ButtonBox.count / across;
/// One for the renderer, one for the system.
const columns_beside = 2;
/// Gaps between them and the box.
const apart = 2;

pub const Button = union(enum) { box: u8, renderer: Renderer, system: System, previous, next };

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

/// The largest font that fits this much text; a character is about half as
/// wide as tall.
fn sizeFor(cell: Box, gap: i32, columns: i32, rows: i32) i32 {
    const room = cell.width - @divTrunc(gap, 2);
    return @min(@divTrunc(room * 20, columns * 11), @divTrunc(room, rows));
}

pub fn deinit(pane: ButtonPane) void {
    pane.face.deinit();
    pane.system_face.deinit();
}

fn cellOf(pane: *const ButtonPane, number: u8) Box {
    const index: i32 = number - 1;
    return pane.cellAt(@mod(index, across), @divTrunc(index, across));
}

/// A cell in the columns beside the box, for a `Renderer` or a `System`.
fn besideCellOf(pane: *const ButtonPane, button: anytype) Box {
    const column: i32 = if (@TypeOf(button) == Renderer) 0 else 1;
    var cell = pane.cellAt(across + column, @backingInt(button));
    cell.x += pane.gap * (apart - 1);
    return cell;
}

fn turnHeight(pane: *const ButtonPane) i32 {
    return pane.head.height + pane.gap;
}

/// A cell in the level row, below columns `first` to `last` of the box.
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
    // Shows the level; not a button.
    .{ .button = null, .first = 1, .last = across - 2 },
    .{ .button = .next, .first = across - 1, .last = across - 1 },
};

/// Square, as on the Digistar panel, and centered in the pane, whose width
/// is set by the dials below.
pub fn cellAt(pane: *const ButtonPane, column: i32, row: i32) Box {
    const columns = across + columns_beside;
    const gaps = pane.gap * (columns + apart - 2);
    const below = pane.turnHeight() + pane.gap * down;
    const by_width = @divTrunc(pane.box.width - 2 * pane.gap - gaps, columns);
    const by_height = @divTrunc(pane.box.height - 2 * pane.gap - below, down);
    const side = @max(@min(by_width, by_height), 0);
    return .{
        .x = pane.box.x + @divTrunc(pane.box.width - columns * side - gaps, 2) + column * (side + pane.gap),
        .y = pane.box.y + @divTrunc(pane.box.height - down * side - below, 2) + row * (side + pane.gap),
        .width = side,
        .height = side,
    };
}

pub fn at(pane: *const ButtonPane, x: i32, y: i32) ?Button {
    for (1..ButtonBox.count + 1) |number| {
        if (pane.cellOf(@intCast(number)).holds(x, y)) return .{ .box = @intCast(number) };
    }
    for (std.enums.values(System)) |button| {
        if (pane.besideCellOf(button).holds(x, y)) return .{ .system = button };
    }
    for (std.enums.values(Renderer)) |button| {
        if (pane.besideCellOf(button).holds(x, y)) return .{ .renderer = button };
    }
    for (turns) |turn| if (pane.turnCell(turn.first, turn.last).holds(x, y)) return turn.button;
    return null;
}

pub fn draw(pane: *const ButtonPane, canvas: *Canvas, player: *const Player, renderer: renderer_buttons.Status, pressed: ?Button) void {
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
        // The other buttons show the effect of a press at once.
        const lit = button.lit(player) or (button == .stop and held_system == button);
        pane.drawBeside(canvas, button, lit, theme.system_lamps, button.label(player));
    }
    for (std.enums.values(Renderer)) |button| {
        const held_now = if (pressed) |it| std.meta.eql(it, .{ .renderer = button }) else false;
        const lit = button.lit(renderer) or (held_now and button.wish(renderer) != null);
        var room: renderer_buttons.Room = undefined;
        pane.drawBeside(canvas, button, lit, if (button.warns(renderer)) theme.warning_lamps else theme.renderer_lamps, button.label(renderer, &room));
    }
    for (turns) |turn| {
        const cell = pane.turnCell(turn.first, turn.last);
        const button = turn.button orelse {
            var buffer: [32]u8 = undefined;
            const level = std.mem.print(&buffer, "LEVEL {d} OF {d}", .{ buttons.level, buttons.levels() }) catch "";
            const fits = @as(i32, @intCast(level.len)) * pane.head.width <= cell.width;
            write(canvas, pane.head, cell, theme.text, if (fits) level else level[@min("LEVEL ".len, level.len)..]);
            continue;
        };
        const down_now = if (pressed) |it| std.meta.eql(it, button) else false;
        canvas.fill(cell, if (down_now) theme.lamp_pressed else theme.lamp);
        write(canvas, pane.head, cell, theme.on_lamp, if (button == .previous) "<" else ">");
    }
}

fn drawBeside(pane: *const ButtonPane, canvas: *Canvas, button: anytype, lit: bool, lamps: theme.Lamps, label: []const u8) void {
    const cell = pane.besideCellOf(button);
    canvas.fill(cell, if (lit) lamps.lit else lamps.dark);
    write(canvas, pane.system_face, cell, if (lit) lamps.on_lit else lamps.on_dark, label);
}

/// Writes lines of text in the middle of a cell.
fn write(canvas: *Canvas, face: Canvas.Font, cell: Box, ink: Canvas.Color, text: []const u8) void {
    const rows: i32 = @intCast(std.mem.countScalar(u8, text, '\n') + 1);
    var y = cell.y + @divTrunc(cell.height - rows * face.height, 2);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| : (y += face.height) {
        const width = @as(i32, @intCast(line.len)) * face.width;
        canvas.text(face, cell.x + @divTrunc(cell.width - width, 2), y, cell, ink, line);
    }
}
