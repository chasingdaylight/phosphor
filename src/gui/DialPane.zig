//! The dials: two columns of four in the middle. Beside each, on the
//! outside, is the menu of what it turns, with the editable value below.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const DialChoice = @import("DialChoice.zig");
const ValueField = @import("ValueField.zig");
const knob = @import("knob.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const dials_constants = @import("../constants/dials.zig");
const Dials = @import("../show/dials/Dials.zig");
const text = @import("../show/dials/text.zig");
const Key = @import("../console/Console.zig").Key;
const Player = @import("../show/Player.zig");
const ShowHistory = @import("../show/History.zig");

const DialPane = @This();

/// A dial held with the mouse, and where the mouse last was across.
const DialDrag = struct { index: usize, last_x: i32, per_turn: f64 };

/// `initial` is the initial state of the field.
const Edit = struct { index: usize, field: ValueField, initial: ValueField, selecting: bool = true };

const switch_label = " Dials Off ";

box: Box,
gap: i32,
title_font: Canvas.Font,
small_font: Canvas.Font,
dragged: ?DialDrag = null,
edit: ?Edit = null,
choice: ?DialChoice = null,
/// Identifies what was last drawn.
drawn_hash: u64 = 0,

pub fn init(canvas: *Canvas, box: Box, title_font: Canvas.Font, gap: i32) Canvas.Error!DialPane {
    var pane: DialPane = .{ .box = box, .gap = gap, .title_font = title_font, .small_font = undefined };
    pane.small_font = try canvas.newFont(@min(title_font.height, @divTrunc(pane.rowHeight() - pane.space(), 2) - 2), false);
    return pane;
}

pub fn deinit(pane: DialPane) void {
    pane.small_font.deinit();
}

fn space(pane: *const DialPane) i32 {
    return @max(1, @divTrunc(pane.gap, 2));
}

fn rowHeight(pane: *const DialPane) i32 {
    const left = pane.box.height - 2 * pane.gap - pane.title_font.height - dials_constants.rows * pane.space();
    return @max(0, @divTrunc(left, dials_constants.rows));
}

pub fn switchBox(pane: *const DialPane) Box {
    const inner = pane.box.inset(pane.gap);
    const width = @as(i32, switch_label.len) * pane.title_font.width;
    return .{ .x = inner.x + @divTrunc(inner.width - width, 2), .y = inner.y, .width = width, .height = pane.title_font.height };
}

fn onRight(index: usize) bool {
    return index >= dials_constants.rows;
}

pub fn knobBox(pane: *const DialPane, index: usize) Box {
    const size = pane.rowHeight();
    const middle = pane.box.x + @divTrunc(pane.box.width, 2);
    const half = @divTrunc(pane.gap, 2);
    const row: i32 = @intCast(index % dials_constants.rows);
    return .{
        .x = if (onRight(index)) middle + half else middle - half - size,
        .y = pane.box.y + pane.gap + pane.title_font.height + pane.space() + row * (size + pane.space()),
        .width = size,
        .height = size,
    };
}

pub fn menuBox(pane: *const DialPane, index: usize) Box {
    const dial = pane.knobBox(index);
    const inner = pane.box.inset(pane.gap);
    const left = if (onRight(index)) dial.right() + pane.gap else inner.x;
    const right = if (onRight(index)) inner.right() else dial.x - pane.gap;
    return .{ .x = left, .y = dial.y, .width = @max(0, right - left), .height = @divTrunc(dial.height - pane.space(), 2) };
}

pub fn valueBox(pane: *const DialPane, index: usize) Box {
    var box = pane.menuBox(index);
    box.y = pane.knobBox(index).bottom() - box.height;
    return box;
}

/// The text area of a menu or a field.
fn textBox(pane: *const DialPane, box: Box) Box {
    return widgets.valueTextArea(pane.small_font, box);
}

/// Between the sides of a menu or a field and its text.
fn textInset(pane: *const DialPane) i32 {
    return widgets.textInset(pane.small_font);
}

/// Whether the pane takes the keys.
pub fn busy(pane: *const DialPane) bool {
    return pane.edit != null or pane.choice != null;
}

/// The value being edited.
pub fn editing(pane: *DialPane) ?*ValueField {
    return if (pane.edit) |*it| &it.field else null;
}

/// Whether a value is being edited at the point.
pub fn editsAt(pane: *const DialPane, x: i32, y: i32) bool {
    return if (pane.edit) |edit| pane.valueBox(edit.index).contains(x, y) else false;
}

fn beginEdit(pane: *DialPane, player: *const Player, index: usize) bool {
    const dials = &player.devices.dials;
    const info = dials.dials[index].variable.info() orelse return false;
    var buffer: text.Buffer = undefined;
    const field: ValueField = .init(text.write(&buffer, info.unit, dials.read(&player.stage, index) orelse return false, .exact));
    pane.edit = .{ .index = index, .field = field, .initial = field };
    return true;
}

/// Null if the typed text is not a value.
fn editedValue(player: *const Player, edit: *const Edit) ?f64 {
    return parseEdit(player.devices.dials.dials[edit.index], edit);
}

fn parseEdit(dial: Dials.Dial, edit: *const Edit) ?f64 {
    return text.parse((dial.variable.info() orelse return null).unit, edit.field.text());
}

/// Ends the editing of a value and applies it if valid. True if the picture
/// changed.
pub fn endEdit(pane: *DialPane, show_history: *ShowHistory) error{OutOfMemory}!bool {
    const player = show_history.player;
    pane.choice = null;
    const edit = pane.edit orelse return false;
    pane.edit = null;
    if (std.mem.eql(u8, edit.field.text(), edit.initial.text())) return false;
    const value = editedValue(player, &edit) orelse return false;
    return show_history.submit(.{ .set = .{ .index = edit.index, .value = value } });
}

/// The mouse button went down anywhere in the window. False if the press was
/// not for the dials.
pub fn press(pane: *DialPane, show_history: *ShowHistory, x: i32, y: i32) error{OutOfMemory}!bool {
    const player = show_history.player;
    const dials = &player.devices.dials;
    if (pane.choice) |*choice| {
        if (choice.list.box.contains(x, y)) {
            if (try choice.click(show_history, x, y)) pane.choice = null;
            return true;
        }
        const same_menu = pane.menuBox(choice.index).contains(x, y);
        pane.choice = null;
        if (same_menu) return true;
    }
    if (pane.edit) |*edit| {
        const box = pane.valueBox(edit.index);
        if (box.contains(x, y)) {
            edit.field.point(edit.field.nearestChar(pane.small_font, pane.textBox(box), x), false);
            edit.selecting = true;
            return true;
        }
        _ = try pane.endEdit(show_history);
    }
    if (!pane.box.contains(x, y)) return false;
    if (pane.switchBox().contains(x, y)) _ = try show_history.submit(.{ .dials_on = !dials.on });
    for (0..dials_constants.count) |index| {
        const dial = pane.knobBox(index);
        if (dial.contains(x, y)) {
            pane.dragged = .{ .index = index, .last_x = x, .per_turn = dials.perTurn(&player.stage, index) };
        } else if (pane.menuBox(index).contains(x, y)) {
            pane.choice = .init(dials, &player.stage, index);
        } else if (pane.valueBox(index).contains(x, y)) {
            // All of it is selected, and moving the mouse does not change that.
            if (pane.beginEdit(player, index)) pane.edit.?.selecting = false;
        }
    }
    return true;
}

pub fn release(pane: *DialPane) void {
    pane.dragged = null;
    if (pane.edit) |*edit| edit.selecting = false;
}

/// `factor` makes a turn finer or coarser. True if the picture changed.
pub fn moved(pane: *DialPane, show_history: *ShowHistory, x: i32, y: i32, factor: f64) error{OutOfMemory}!bool {
    const player = show_history.player;
    if (pane.choice) |*choice| _ = choice.hover(&player.stage, x, y);
    if (pane.edit) |*edit| if (edit.selecting) edit.field.point(edit.field.nearestChar(pane.small_font, pane.textBox(pane.valueBox(edit.index)), x), true);
    const dragged = if (pane.dragged) |*it| it else return false;
    // Sideways, also outside the dial: the mouse does not go around it.
    const turns = @as(f64, @floatFromInt(x - dragged.last_x)) / (dials_constants.drag_columns * @as(f64, @floatFromInt(pane.small_font.width)));
    dragged.last_x = x;
    if (turns == 0) return false;
    return show_history.turn(dragged.index, turns, dragged.per_turn * factor);
}

pub const WheelResult = enum { elsewhere, here, turned };

pub fn wheel(pane: *DialPane, show_history: *ShowHistory, x: i32, y: i32, lines: i32, factor: f64) error{OutOfMemory}!WheelResult {
    const player = show_history.player;
    // A dial that is held turns wherever the mouse is.
    if (pane.dragged) |held| {
        return if (try show_history.turn(held.index, @as(f64, @floatFromInt(lines)) * dials_constants.turn_per_wheel_line, held.per_turn * factor)) .turned else .here;
    }
    if (pane.choice) |*choice| {
        if (choice.list.box.contains(x, y)) {
            choice.scroll(&player.stage, lines);
            return .here;
        }
    }
    if (!pane.box.contains(x, y)) return .elsewhere;
    const dials = &player.devices.dials;
    for (0..dials_constants.count) |index| {
        if (!pane.knobBox(index).contains(x, y)) continue;
        const per_turn = dials.perTurn(&player.stage, index) * factor;
        if (try show_history.turn(index, @as(f64, @floatFromInt(lines)) * dials_constants.turn_per_wheel_line, per_turn)) return .turned;
    }
    return .here;
}

/// Handles a key while `busy`. True if the picture changed.
pub fn key(pane: *DialPane, show_history: *ShowHistory, pressed: Key, extend: bool) error{OutOfMemory}!bool {
    const player = show_history.player;
    if (pane.choice) |*choice| {
        if (try choice.press(show_history, pressed)) pane.choice = null;
        return false;
    }
    const edit = if (pane.edit) |*it| it else return false;
    switch (pressed) {
        .escape => pane.edit = null,
        // An invalid number stays, to be corrected.
        .enter => if (editedValue(player, edit) != null) return pane.endEdit(show_history),
        .tab => {
            const from = edit.index;
            const edited = try pane.endEdit(show_history);
            for (1..dials_constants.count) |offset| if (pane.beginEdit(player, (from + offset) % dials_constants.count)) break;
            if (pane.edit) |*next| next.selecting = false;
            return edited;
        },
        else => edit.field.press(pressed, extend),
    }
    return false;
}

/// Whether anything looks different from when it was last drawn.
pub fn changed(pane: *const DialPane, player: *const Player, blink_on: bool) bool {
    return pane.stateHash(player, blink_on) != pane.drawn_hash;
}

fn stateHash(pane: *const DialPane, player: *const Player, blink_on: bool) u64 {
    const dials = &player.devices.dials;
    var hash: std.hash.Wyhash = .init(0);
    hash.update(&.{ @intFromBool(dials.on), @intFromBool(blink_on and pane.edit != null) });
    for (dials.dials, 0..) |dial, index| {
        const value = dials.read(&player.stage, index);
        hash.update(&.{ @backingInt(dial.variable), @intFromBool(value != null) });
        hash.update(std.mem.asBytes(&@as(f64, value orelse 0)));
        hash.update(std.mem.asBytes(&dial.angle));
        hash.update(if (dial.object) |it| it.name else "");
    }
    return hash.final();
}

/// Where the list is drawn; null if it is closed.
pub fn listBox(pane: *const DialPane) ?Box {
    return if (pane.choice) |choice| choice.list.box else null;
}

pub fn draw(pane: *DialPane, canvas: *Canvas, player: *const Player, blink_on: bool) void {
    const dials = &player.devices.dials;
    pane.drawn_hash = pane.stateHash(player, blink_on);
    canvas.fill(pane.box, theme.panel);
    widgets.textBox(canvas, pane.title_font, pane.switchBox(), if (dials.on) " Dials On" else switch_label, .{ .fill = if (dials.on) theme.lamp else theme.lamp_dim, .edge = null, .color = theme.on_lamp, .side = .left });
    for (dials.dials, 0..) |dial, index| {
        const value = dials.read(&player.stage, index);
        const live = dials.on and value != null;
        knob.draw(canvas, pane.knobBox(index), dial.angle, .{
            .rim = theme.knob_rim,
            .face = if (live) theme.knob else theme.knob_dim,
            .notch = if (live) theme.knob_notch else theme.knob_rim,
        });
        pane.drawMenu(canvas, pane.menuBox(index), dial);
        pane.drawValue(canvas, index, dial, value, blink_on);
    }
    if (pane.choice) |*choice| choice.draw(canvas, &player.stage, pane.small_font, pane.menuBox(choice.index), .{
        .x = pane.box.x,
        .width = pane.box.width,
        .height = @intCast(canvas.height),
    });
}

fn drawMenu(pane: *const DialPane, canvas: *Canvas, box: Box, dial: Dials.Dial) void {
    const text_area = widgets.choiceTextArea(pane.small_font, box);
    var buffer: [96]u8 = undefined;
    const label = dial.variable.label();
    const info = dial.variable.info();
    const named = dial.object != null and info != null and info.?.of != .observer;
    // The object name is shortened first, down to a few letters.
    const columns: usize = @intCast(@divTrunc(text_area.width, pane.small_font.width));
    const name = if (named) dial.object.?.name else "";
    const menu_text = if (named) std.mem.print(&buffer, "{s}: {s}", .{ name[0..@min(name.len, 60, @max(3, columns -| (label.len + 2)))], label }) catch label else label;
    widgets.choice(canvas, pane.small_font, box, menu_text, .{ .fill = theme.edge, .edge = null, .color = if (dial.variable == .none) theme.faint else theme.text });
}

fn drawValue(pane: *DialPane, canvas: *Canvas, index: usize, dial: Dials.Dial, value: ?f64, blink_on: bool) void {
    const box = pane.valueBox(index);
    const small_font = pane.small_font;
    if (pane.edit) |*edit| if (edit.index == index) {
        return widgets.editBox(canvas, small_font, box, &edit.field, parseEdit(dial, edit) != null, blink_on);
    };
    const info = dial.variable.info() orelse return widgets.textBox(canvas, small_font, box, "", .{});
    const number = value orelse return widgets.textBox(canvas, small_font, box, "no such object", .{ .color = theme.faint, .side = .left, .inset = pane.textInset() });
    // The unit at the right, and the number in what is left of it.
    const unit = text.suffix(info.unit);
    widgets.textBox(canvas, small_font, box, unit, .{ .color = theme.faint, .side = .right, .inset = pane.textInset() });
    const number_box = box.clipped(box.x, box.right() - @as(i32, @intCast(unit.len)) * small_font.width);
    var buffer: text.Buffer = undefined;
    widgets.textBox(canvas, small_font, number_box, text.write(&buffer, info.unit, number, .short), .{ .fill = null, .edge = null, .side = .left, .inset = pane.textInset() });
}
