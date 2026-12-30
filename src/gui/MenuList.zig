//! The list that opens from a menu box: which entries show, which one is
//! under the mouse or the keys, and its frame. The owner knows the entries
//! and draws each row.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const Key = @import("../console/Console.zig").Key;

const MenuList = @This();

/// The first visible entry, and the one under the mouse or the keys.
first: usize = 0,
picked: usize = 0,
/// Where it was last drawn, and how many entries fit.
box: Box = .{},
room: usize = 1,

pub const Row = struct {
    /// Which entry.
    at: usize,
    line: Box,
    /// Where its text begins: below the text of the menu box.
    left: i32,
    picked: bool,

    /// The color of plain text in it.
    pub fn color(it: Row) Canvas.Color {
        return if (it.picked) theme.phosphor else theme.text;
    }
};

/// What a key does to the list.
pub const Pressed = enum { stays, closes, takes };

/// Picks the entry at a point. False if there is none.
pub fn hover(list: *MenuList, count: usize, x: i32, y: i32) bool {
    if (!list.box.holds(x, y)) return false;
    const index: usize = @intCast(@divTrunc((y - list.box.y) * @as(i32, @intCast(list.room)), list.box.height));
    if (list.first + index >= count) return false;
    list.picked = list.first + index;
    return true;
}

pub fn scroll(list: *MenuList, count: usize, lines: i32) void {
    const last = count -| list.room;
    list.first = @intCast(std.math.clamp(@as(i64, @intCast(list.first)) - lines, 0, @as(i64, @intCast(last))));
    list.picked = std.math.clamp(list.picked, list.first, list.first + list.room - 1);
}

/// `count` is not zero.
pub fn press(list: *MenuList, count: usize, key: Key) Pressed {
    const last = count - 1;
    list.picked = switch (key) {
        .escape, .tab => return .closes,
        .enter => return .takes,
        .up => list.picked -| 1,
        .down => @min(list.picked + 1, last),
        .page_up => list.picked -| list.room,
        .page_down => @min(list.picked + list.room, last),
        .home => 0,
        .end => last,
        else => return .stays,
    };
    list.first = std.math.clamp(list.first, (list.picked + 1) -| list.room, list.picked);
    return .stays;
}

/// Places the list below or above `menu`, whichever has more room, within
/// `limits`, and clears it. `count` is not zero. Then draw each `row` and
/// call `frame`.
pub fn open(list: *MenuList, canvas: *Canvas, count: usize, font: Canvas.Font, menu: Box, limits: Box, wide: i32) void {
    const under = limits.bottom() - menu.bottom();
    const over = menu.y - limits.y;
    const high = @as(i32, @intCast(count)) * font.height;
    const below = under >= high or under >= over;
    list.room = @intCast(std.math.clamp(@divTrunc(if (below) under else over, font.height), 1, @as(i32, @intCast(count))));
    list.first = @min(list.first, count - list.room);
    if (list.picked >= count) list.picked = 0;
    if (list.picked < list.first or list.picked >= list.first + list.room) list.first = @min(list.picked, count - list.room);
    const width = @min(wide, limits.width);
    const height = @as(i32, @intCast(list.room)) * font.height;
    list.box = .{
        .x = std.math.clamp(menu.x, limits.x, limits.right() - width),
        .y = if (below) menu.bottom() else menu.y - height,
        .width = width,
        .height = height,
    };
    canvas.fill(list.box, theme.panel);
}

/// A visible row, with its background drawn; `index` counts from the top.
pub fn row(list: *const MenuList, canvas: *Canvas, font: Canvas.Font, index: usize) Row {
    const at = list.first + index;
    const line: Box = .{ .x = list.box.x, .y = list.box.y + @as(i32, @intCast(index)) * font.height, .width = list.box.width, .height = font.height };
    if (at == list.picked) canvas.fill(line, theme.selection);
    return .{ .at = at, .line = line, .left = line.x + widgets.pad(font), .picked = at == list.picked };
}

pub fn frame(list: *const MenuList, canvas: *Canvas) void {
    canvas.outline(list.box, theme.edge);
}
