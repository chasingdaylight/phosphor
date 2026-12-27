//! The list that opens from a dial's menu: what the dial turns, and on a
//! second page, of which object.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const Dials = @import("../show/dials/Dials.zig");
const text = @import("../show/dials/text.zig");
const Key = @import("../console/Console.zig").Key;
const Stage = @import("../show/Stage.zig");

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
/// Whose the variables are; null for the observer's.
object: ?Dials.Object,
/// The first entry shown, and the one under the mouse or the keys.
first: usize = 0,
picked: usize = 0,
/// Where it was drawn last, and how many entries there is room for.
box: Box = .{},
room: usize = 1,

/// The present choice is picked.
pub fn init(dials: *const Dials, stage: *const Stage, index: usize) DialChoice {
    const dial = dials.dials[index];
    var choice: DialChoice = .{ .index = index, .object = dial.object };
    var at: usize = 0;
    while (choice.item(stage, at)) |found| : (at += 1) {
        if (found == .variable and found.variable == dial.variable) choice.picked = at;
    }
    return choice;
}

fn item(choice: *const DialChoice, stage: *const Stage, wanted: usize) ?Item {
    if (wanted == 0) return if (choice.page == .variables) .of else .observer;
    var at: usize = 0;
    switch (choice.page) {
        .variables => for (std.enums.values(Dials.Variable)) |variable| {
            // Those of the observer that are no object's, like the date,
            // stay within reach.
            if (!Dials.fits(variable, choice.object == null) and !Dials.fits(variable, true)) continue;
            at += 1;
            if (at == wanted) return .{ .variable = variable };
        },
        .objects => for (stage.bodies.items[1..]) |body| {
            if (body.name.len == 0 or body.fixed != null) continue;
            at += 1;
            if (at == wanted) return .{ .object = .{ .name = body.name, .scope = body.owner orelse 0 } };
        },
    }
    return null;
}

fn count(choice: *const DialChoice, stage: *const Stage) usize {
    var at: usize = 0;
    while (choice.item(stage, at) != null) at += 1;
    return at;
}

/// Takes the entry that is picked. True if the list is done with.
fn take(choice: *DialChoice, dials: *Dials, stage: *const Stage) bool {
    switch (choice.item(stage, choice.picked) orelse return true) {
        .of => {
            choice.page = .objects;
            choice.first = 0;
            choice.picked = 0;
        },
        .variable => |variable| {
            dials.choose(choice.index, variable, choice.object);
            return true;
        },
        .observer => choice.turnTo(dials, null),
        .object => |object| choice.turnTo(dials, object),
    }
    return false;
}

/// The dial keeps what it turns, if the object has that.
fn turnTo(choice: *DialChoice, dials: *Dials, object: ?Dials.Object) void {
    const variable = dials.dials[choice.index].variable;
    const kept = Dials.fits(variable, object == null) or Dials.fits(variable, true);
    choice.* = .{ .index = choice.index, .object = object };
    dials.choose(choice.index, if (kept) variable else .none, object);
}

/// True if the list is done with.
pub fn click(choice: *DialChoice, dials: *Dials, stage: *const Stage, x: i32, y: i32) bool {
    return if (choice.hover(stage, x, y)) choice.take(dials, stage) else false;
}

/// False if there is no entry.
pub fn hover(choice: *DialChoice, stage: *const Stage, x: i32, y: i32) bool {
    if (!choice.box.holds(x, y)) return false;
    const row: usize = @intCast(@divTrunc((y - choice.box.y) * @as(i32, @intCast(choice.room)), choice.box.height));
    if (choice.first + row >= choice.count(stage)) return false;
    choice.picked = choice.first + row;
    return true;
}

pub fn scroll(choice: *DialChoice, stage: *const Stage, lines: i32) void {
    const last = choice.count(stage) -| choice.room;
    choice.first = @intCast(std.math.clamp(@as(i64, @intCast(choice.first)) - lines, 0, @as(i64, @intCast(last))));
    choice.picked = std.math.clamp(choice.picked, choice.first, choice.first + choice.room - 1);
}

/// True if the list is done with.
pub fn press(choice: *DialChoice, dials: *Dials, stage: *const Stage, key: Key) bool {
    const last = choice.count(stage) - 1;
    choice.picked = switch (key) {
        .escape, .tab => return true,
        .enter => return choice.take(dials, stage),
        .up => choice.picked -| 1,
        .down => @min(choice.picked + 1, last),
        .page_up => choice.picked -| choice.room,
        .page_down => @min(choice.picked + choice.room, last),
        .home => 0,
        .end => last,
        else => return false,
    };
    choice.first = std.math.clamp(choice.first, (choice.picked + 1) -| choice.room, choice.picked);
    return false;
}

/// Below or above `menu`, where there is more room, within `limits`.
pub fn draw(choice: *DialChoice, canvas: *Canvas, stage: *const Stage, font: Canvas.Font, menu: Box, limits: Box) void {
    const all = choice.count(stage);
    const under = limits.bottom() - menu.bottom();
    const over = menu.y - limits.y;
    const high = @as(i32, @intCast(all)) * font.height;
    const below = under >= high or under >= over;
    choice.room = @intCast(std.math.clamp(@divTrunc(if (below) under else over, font.height), 1, @as(i32, @intCast(all))));
    choice.first = @min(choice.first, all - choice.room);
    if (choice.picked >= all) choice.picked = 0;
    if (choice.picked < choice.first or choice.picked >= choice.first + choice.room) choice.first = @min(choice.picked, all - choice.room);
    const width = @min(columns * font.width, limits.width);
    const height = @as(i32, @intCast(choice.room)) * font.height;
    choice.box = .{
        .x = std.math.clamp(menu.x, limits.x, limits.right() - width),
        .y = if (below) menu.bottom() else menu.y - height,
        .width = width,
        .height = height,
    };
    canvas.fill(choice.box, theme.panel);
    for (0..choice.room) |row| {
        const at = choice.first + row;
        const line: Box = .{ .x = choice.box.x, .y = choice.box.y + @as(i32, @intCast(row)) * font.height, .width = width, .height = font.height };
        if (at == choice.picked) canvas.fill(line, theme.selection);
        const color: Canvas.Color = if (at == choice.picked) theme.phosphor else theme.text;
        const left = line.x + font.width;
        switch (choice.item(stage, at) orelse break) {
            .of => {
                var buffer: [columns]u8 = undefined;
                const name = if (choice.object) |it| it.name else "observer";
                canvas.text(font, left, line.y, line, theme.phosphor, std.mem.print(&buffer, "of {s} ...", .{name}) catch "of another ...");
            },
            .variable => |variable| {
                canvas.text(font, left, line.y, line, color, variable.label());
                const info = variable.info() orelse continue;
                const unit = text.suffix(info.unit);
                canvas.text(font, line.right() - @as(i32, @intCast(unit.len + 1)) * font.width, line.y, line, theme.faint, unit);
            },
            .observer => canvas.text(font, left, line.y, line, color, "observer"),
            .object => |object| canvas.text(font, left, line.y, line, color, object.name),
        }
    }
    canvas.outline(choice.box, theme.edge);
}
