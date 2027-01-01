//! The list that opens from the menu of a dial: what the dial turns and, on
//! a second page, of which object.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const MenuList = @import("MenuList.zig");
const Dials = @import("../show/dials/Dials.zig");
const text = @import("../show/dials/text.zig");
const Key = @import("../console/Console.zig").Key;
const Stage = @import("../show/Stage.zig");
const ShowHistory = @import("../show/History.zig");

const DialChoice = @This();

const columns = 27;

pub const Page = enum { variables, objects };

const Item = union(enum) {
    /// Leads to the other page.
    of,
    variable: Dials.Variable,
    observer,
    object: Dials.Object,
};

index: usize,
page: Page = .variables,
/// The owner of the variables; null for the observer.
object: ?Dials.Object,
list: MenuList = .{},

/// Starts with the present choice picked.
pub fn init(dials: *const Dials, stage: *const Stage, index: usize) DialChoice {
    const dial = dials.dials[index];
    var choice: DialChoice = .{ .index = index, .object = dial.object };
    var at: usize = 0;
    while (choice.item(stage, at)) |found| : (at += 1) {
        if (found == .variable and found.variable == dial.variable) choice.list.highlighted = at;
    }
    return choice;
}

fn item(choice: *const DialChoice, stage: *const Stage, position: usize) ?Item {
    if (position == 0) return if (choice.page == .variables) .of else .observer;
    var at: usize = 0;
    switch (choice.page) {
        .variables => for (std.enums.values(Dials.Variable)) |variable| {
            // Observer variables that no object has, like the date, are always
            // listed.
            if (!Dials.fits(variable, choice.object == null) and !Dials.fits(variable, true)) continue;
            at += 1;
            if (at == position) return .{ .variable = variable };
        },
        .objects => for (stage.bodies.items[1..]) |body| {
            if (body.name.len == 0 or body.fixed != null) continue;
            at += 1;
            if (at == position) return .{ .object = .{ .name = body.name, .scope = body.owner orelse 0 } };
        },
    }
    return null;
}

fn count(choice: *const DialChoice, stage: *const Stage) usize {
    var at: usize = 0;
    while (choice.item(stage, at) != null) at += 1;
    return at;
}

/// Takes the picked entry. True if the list can close.
fn chooseHighlighted(choice: *DialChoice, show_history: *ShowHistory) error{OutOfMemory}!bool {
    switch (choice.item(&show_history.player.stage, choice.list.highlighted) orelse return true) {
        .of => {
            choice.page = .objects;
            choice.list.first = 0;
            choice.list.highlighted = 0;
        },
        .variable => |variable| {
            _ = try show_history.submit(.{ .choose = .{ .index = choice.index, .variable = variable, .object = choice.object } });
            return true;
        },
        .observer => try choice.selectObject(show_history, null),
        .object => |object| try choice.selectObject(show_history, object),
    }
    return false;
}

/// The dial keeps its variable if the object has it.
fn selectObject(choice: *DialChoice, show_history: *ShowHistory, object: ?Dials.Object) error{OutOfMemory}!void {
    const variable = show_history.player.devices.dials.dials[choice.index].variable;
    const keeps_variable = Dials.fits(variable, object == null) or Dials.fits(variable, true);
    choice.* = .{ .index = choice.index, .object = object };
    _ = try show_history.submit(.{ .choose = .{ .index = choice.index, .variable = if (keeps_variable) variable else .none, .object = object } });
}

/// True if the list can close.
pub fn click(choice: *DialChoice, show_history: *ShowHistory, x: i32, y: i32) error{OutOfMemory}!bool {
    return if (choice.hover(&show_history.player.stage, x, y)) choice.chooseHighlighted(show_history) else false;
}

/// False if there is no entry at the point.
pub fn hover(choice: *DialChoice, stage: *const Stage, x: i32, y: i32) bool {
    return choice.list.hover(choice.count(stage), x, y);
}

pub fn scroll(choice: *DialChoice, stage: *const Stage, lines: i32) void {
    choice.list.scroll(choice.count(stage), lines);
}

/// True if the list can close.
pub fn press(choice: *DialChoice, show_history: *ShowHistory, key: Key) error{OutOfMemory}!bool {
    return switch (choice.list.press(choice.count(&show_history.player.stage), key)) {
        .stays => false,
        .closes => true,
        .takes => choice.chooseHighlighted(show_history),
    };
}

/// Below or above `menu`, whichever has more room, within `limits`.
pub fn draw(choice: *DialChoice, canvas: *Canvas, stage: *const Stage, font: Canvas.Font, menu: Box, limits: Box) void {
    choice.list.open(canvas, choice.count(stage), font, menu, limits, columns * font.width);
    for (0..choice.list.visible_rows) |index| {
        const row = choice.list.row(canvas, font, index);
        const line = row.line;
        const color = row.color();
        const left = row.left;
        switch (choice.item(stage, row.entry) orelse break) {
            .of => {
                var buffer: [columns]u8 = undefined;
                const name = if (choice.object) |it| it.name else "observer";
                canvas.text(font, left, line.y, line, theme.phosphor, std.mem.print(&buffer, "of {s} ...", .{name}) catch "of another ...");
            },
            .variable => |variable| {
                canvas.text(font, left, line.y, line, color, variable.label());
                const info = variable.info() orelse continue;
                const unit = text.suffix(info.unit);
                canvas.text(font, line.right() - (left - line.x) - @as(i32, @intCast(unit.len)) * font.width, line.y, line, theme.faint, unit);
            },
            .observer => canvas.text(font, left, line.y, line, color, "observer"),
            .object => |object| canvas.text(font, left, line.y, line, color, object.name),
        }
    }
    choice.list.frame(canvas);
}
