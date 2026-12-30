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
const usual = @import("../constants/dials.zig");
const Dials = @import("../show/dials/Dials.zig");
const text = @import("../show/dials/text.zig");
const Key = @import("../console/Console.zig").Key;
const Player = @import("../show/Player.zig");
const ShowHistory = @import("../show/History.zig");

const DialPane = @This();

/// A dial held with the mouse, and where the mouse last was across.
const Held = struct { index: usize, last: i32, per_turn: f64 };

/// `before` is the initial state of the field.
const Edit = struct { index: usize, field: ValueField, before: ValueField, held: bool = true };

const switch_words = " Dials Off ";

box: Box,
gap: i32,
head: Canvas.Font,
face: Canvas.Font,
held: ?Held = null,
edit: ?Edit = null,
choice: ?DialChoice = null,
/// Identifies what was last drawn.
drawn: u64 = 0,

pub fn init(canvas: *Canvas, box: Box, head: Canvas.Font, gap: i32) Canvas.Error!DialPane {
    var pane: DialPane = .{ .box = box, .gap = gap, .head = head, .face = undefined };
    pane.face = try canvas.newFont(@min(head.height, @divTrunc(pane.rowHeight() - pane.space(), 2) - 2), false);
    return pane;
}

pub fn deinit(pane: DialPane) void {
    pane.face.deinit();
}

fn space(pane: *const DialPane) i32 {
    return @max(1, @divTrunc(pane.gap, 2));
}

fn rowHeight(pane: *const DialPane) i32 {
    const left = pane.box.height - 2 * pane.gap - pane.head.height - usual.rows * pane.space();
    return @max(0, @divTrunc(left, usual.rows));
}

pub fn switchBox(pane: *const DialPane) Box {
    const inner = pane.box.inset(pane.gap);
    const width = @as(i32, switch_words.len) * pane.head.width;
    return .{ .x = inner.x + @divTrunc(inner.width - width, 2), .y = inner.y, .width = width, .height = pane.head.height };
}

fn onRight(index: usize) bool {
    return index >= usual.rows;
}

pub fn knobBox(pane: *const DialPane, index: usize) Box {
    const size = pane.rowHeight();
    const middle = pane.box.x + @divTrunc(pane.box.width, 2);
    const half = @divTrunc(pane.gap, 2);
    const row: i32 = @intCast(index % usual.rows);
    return .{
        .x = if (onRight(index)) middle + half else middle - half - size,
        .y = pane.box.y + pane.gap + pane.head.height + pane.space() + row * (size + pane.space()),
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
    return widgets.valueRoom(pane.face, box);
}

/// Between the sides of a menu or a field and its text.
fn pad(pane: *const DialPane) i32 {
    return widgets.pad(pane.face);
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
    return if (pane.edit) |edit| pane.valueBox(edit.index).holds(x, y) else false;
}

fn begin(pane: *DialPane, player: *const Player, index: usize) bool {
    const dials = &player.devices.dials;
    const info = dials.dials[index].variable.info() orelse return false;
    var buffer: text.Buffer = undefined;
    const field: ValueField = .init(text.write(&buffer, info.unit, dials.read(&player.stage, index) orelse return false, .exact));
    pane.edit = .{ .index = index, .field = field, .before = field };
    return true;
}

/// Null if the typed text is not a value.
fn wanted(player: *const Player, edit: *const Edit) ?f64 {
    return typed(player.devices.dials.dials[edit.index], edit);
}

fn typed(dial: Dials.Dial, edit: *const Edit) ?f64 {
    return text.parse((dial.variable.info() orelse return null).unit, edit.field.text());
}

/// Ends the editing of a value and applies it if valid. True if the picture
/// changed.
pub fn leave(pane: *DialPane, past: *ShowHistory) error{OutOfMemory}!bool {
    const player = past.player;
    pane.choice = null;
    const edit = pane.edit orelse return false;
    pane.edit = null;
    if (std.mem.eql(u8, edit.field.text(), edit.before.text())) return false;
    const value = wanted(player, &edit) orelse return false;
    return past.submit(.{ .set = .{ .index = edit.index, .value = value } });
}

/// The mouse button went down anywhere in the window. False if the press was
/// not for the dials.
pub fn press(pane: *DialPane, past: *ShowHistory, x: i32, y: i32) error{OutOfMemory}!bool {
    const player = past.player;
    const dials = &player.devices.dials;
    if (pane.choice) |*choice| {
        if (choice.list.box.holds(x, y)) {
            if (try choice.click(past, x, y)) pane.choice = null;
            return true;
        }
        const again = pane.menuBox(choice.index).holds(x, y);
        pane.choice = null;
        if (again) return true;
    }
    if (pane.edit) |*edit| {
        const box = pane.valueBox(edit.index);
        if (box.holds(x, y)) {
            edit.field.point(edit.field.near(pane.face, pane.textBox(box), x), false);
            edit.held = true;
            return true;
        }
        _ = try pane.leave(past);
    }
    if (!pane.box.holds(x, y)) return false;
    if (pane.switchBox().holds(x, y)) _ = try past.submit(.{ .dials_on = !dials.on });
    for (0..usual.count) |index| {
        const dial = pane.knobBox(index);
        if (dial.holds(x, y)) {
            pane.held = .{ .index = index, .last = x, .per_turn = dials.perTurn(&player.stage, index) };
        } else if (pane.menuBox(index).holds(x, y)) {
            pane.choice = .init(dials, &player.stage, index);
        } else if (pane.valueBox(index).holds(x, y)) {
            // All of it is selected, and moving the mouse does not change that.
            if (pane.begin(player, index)) pane.edit.?.held = false;
        }
    }
    return true;
}

pub fn release(pane: *DialPane) void {
    pane.held = null;
    if (pane.edit) |*edit| edit.held = false;
}

/// `share` makes a turn finer or coarser. True if the picture changed.
pub fn moved(pane: *DialPane, past: *ShowHistory, x: i32, y: i32, share: f64) error{OutOfMemory}!bool {
    const player = past.player;
    if (pane.choice) |*choice| _ = choice.hover(&player.stage, x, y);
    if (pane.edit) |*edit| if (edit.held) edit.field.point(edit.field.near(pane.face, pane.textBox(pane.valueBox(edit.index)), x), true);
    const held = if (pane.held) |*it| it else return false;
    // Sideways, also outside the dial: the mouse does not go around it.
    const way = @as(f64, @floatFromInt(x - held.last)) / (usual.drag_columns * @as(f64, @floatFromInt(pane.face.width)));
    held.last = x;
    if (way == 0) return false;
    return past.turn(held.index, way, held.per_turn * share);
}

pub const Wheeled = enum { elsewhere, here, turned };

pub fn wheel(pane: *DialPane, past: *ShowHistory, x: i32, y: i32, lines: i32, share: f64) error{OutOfMemory}!Wheeled {
    const player = past.player;
    // A dial that is held turns wherever the mouse is.
    if (pane.held) |held| {
        return if (try past.turn(held.index, @as(f64, @floatFromInt(lines)) * usual.turn_per_wheel_line, held.per_turn * share)) .turned else .here;
    }
    if (pane.choice) |*choice| {
        if (choice.list.box.holds(x, y)) {
            choice.scroll(&player.stage, lines);
            return .here;
        }
    }
    if (!pane.box.holds(x, y)) return .elsewhere;
    const dials = &player.devices.dials;
    for (0..usual.count) |index| {
        if (!pane.knobBox(index).holds(x, y)) continue;
        const per_turn = dials.perTurn(&player.stage, index) * share;
        if (try past.turn(index, @as(f64, @floatFromInt(lines)) * usual.turn_per_wheel_line, per_turn)) return .turned;
    }
    return .here;
}

/// Handles a key while `busy`. True if the picture changed.
pub fn key(pane: *DialPane, past: *ShowHistory, pressed: Key, extend: bool) error{OutOfMemory}!bool {
    const player = past.player;
    if (pane.choice) |*choice| {
        if (try choice.press(past, pressed)) pane.choice = null;
        return false;
    }
    const edit = if (pane.edit) |*it| it else return false;
    switch (pressed) {
        .escape => pane.edit = null,
        // An invalid number stays, to be corrected.
        .enter => if (wanted(player, edit) != null) return pane.leave(past),
        .tab => {
            const from = edit.index;
            const other = try pane.leave(past);
            for (1..usual.count) |on| if (pane.begin(player, (from + on) % usual.count)) break;
            if (pane.edit) |*next| next.held = false;
            return other;
        },
        else => edit.field.press(pressed, extend),
    }
    return false;
}

/// Whether anything looks different from when it was last drawn.
pub fn changed(pane: *const DialPane, player: *const Player, blink_on: bool) bool {
    return pane.look(player, blink_on) != pane.drawn;
}

fn look(pane: *const DialPane, player: *const Player, blink_on: bool) u64 {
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
    pane.drawn = pane.look(player, blink_on);
    canvas.fill(pane.box, theme.panel);
    widgets.textBox(canvas, pane.head, pane.switchBox(), if (dials.on) " Dials On" else switch_words, .{ .fill = if (dials.on) theme.lamp else theme.lamp_dim, .edge = null, .color = theme.on_lamp, .side = .left });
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
    if (pane.choice) |*choice| choice.draw(canvas, &player.stage, pane.face, pane.menuBox(choice.index), .{
        .x = pane.box.x,
        .width = pane.box.width,
        .height = @intCast(canvas.height),
    });
}

fn drawMenu(pane: *const DialPane, canvas: *Canvas, box: Box, dial: Dials.Dial) void {
    const room = widgets.choiceRoom(pane.face, box);
    var buffer: [96]u8 = undefined;
    const label = dial.variable.label();
    const info = dial.variable.info();
    const named = dial.object != null and info != null and info.?.of != .observer;
    // The object name is shortened first, down to a few letters.
    const columns: usize = @intCast(@divTrunc(room.width, pane.face.width));
    const name = if (named) dial.object.?.name else "";
    const words = if (named) std.mem.print(&buffer, "{s}: {s}", .{ name[0..@min(name.len, 60, @max(3, columns -| (label.len + 2)))], label }) catch label else label;
    widgets.choice(canvas, pane.face, box, words, .{ .fill = theme.edge, .edge = null, .color = if (dial.variable == .none) theme.faint else theme.text });
}

fn drawValue(pane: *DialPane, canvas: *Canvas, index: usize, dial: Dials.Dial, value: ?f64, blink_on: bool) void {
    const box = pane.valueBox(index);
    const face = pane.face;
    if (pane.edit) |*edit| if (edit.index == index) {
        return widgets.editBox(canvas, face, box, &edit.field, typed(dial, edit) != null, blink_on);
    };
    const info = dial.variable.info() orelse return widgets.textBox(canvas, face, box, "", .{});
    const number = value orelse return widgets.textBox(canvas, face, box, "no such object", .{ .color = theme.faint, .side = .left, .inset = pane.pad() });
    // The unit at the right, and the number in what is left of it.
    const unit = text.suffix(info.unit);
    widgets.textBox(canvas, face, box, unit, .{ .color = theme.faint, .side = .right, .inset = pane.pad() });
    const rest = box.clipped(box.x, box.right() - @as(i32, @intCast(unit.len)) * face.width);
    var buffer: text.Buffer = undefined;
    widgets.textBox(canvas, face, rest, text.write(&buffer, info.unit, number, .short), .{ .fill = null, .edge = null, .side = .left, .inset = pane.pad() });
}
