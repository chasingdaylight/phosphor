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
highlighted: usize = 0,
/// Where it was last drawn, and how many entries fit.
box: Box = .{},
visible_rows: usize = 1,

pub const Row = struct {
    /// Which entry.
    entry: usize,
    line: Box,
    /// Where its text begins: below the text of the menu box.
    left: i32,
    highlighted: bool,

    /// The color of plain text in it.
    pub fn color(it: Row) Canvas.Color {
        return if (it.highlighted) theme.phosphor else theme.text;
    }
};

/// What a key does to the list.
pub const KeyResult = enum { stays, closes, takes };

/// Picks the entry at a point. False if there is none.
pub fn hover(list: *MenuList, count: usize, x: i32, y: i32) bool {
    if (!list.box.contains(x, y)) return false;
    const index: usize = @intCast(@divTrunc((y - list.box.y) * @as(i32, @intCast(list.visible_rows)), list.box.height));
    if (list.first + index >= count) return false;
    list.highlighted = list.first + index;
    return true;
}

pub fn scroll(list: *MenuList, count: usize, lines: i32) void {
    const last = count -| list.visible_rows;
    list.first = @intCast(std.math.clamp(@as(i64, @intCast(list.first)) - lines, 0, @as(i64, @intCast(last))));
    list.highlighted = std.math.clamp(list.highlighted, list.first, list.first + list.visible_rows - 1);
}

/// `count` is not zero.
pub fn press(list: *MenuList, count: usize, key: Key) KeyResult {
    const last = count - 1;
    list.highlighted = switch (key) {
        .escape, .tab => return .closes,
        .enter => return .takes,
        .up => list.highlighted -| 1,
        .down => @min(list.highlighted + 1, last),
        .page_up => list.highlighted -| list.visible_rows,
        .page_down => @min(list.highlighted + list.visible_rows, last),
        .home => 0,
        .end => last,
        else => return .stays,
    };
    list.first = std.math.clamp(list.first, (list.highlighted + 1) -| list.visible_rows, list.highlighted);
    return .stays;
}

/// Places the list below or above `menu`, whichever has more room, within
/// `limits`, and clears it. `count` is not zero. Then draw each `row` and
/// call `frame`.
pub fn open(list: *MenuList, canvas: *Canvas, count: usize, font: Canvas.Font, menu: Box, limits: Box, max_width: i32) void {
    const space_below = limits.bottom() - menu.bottom();
    const space_above = menu.y - limits.y;
    const full_height = @as(i32, @intCast(count)) * font.height;
    const below = space_below >= full_height or space_below >= space_above;
    list.visible_rows = @intCast(std.math.clamp(@divTrunc(if (below) space_below else space_above, font.height), 1, @as(i32, @intCast(count))));
    list.first = @min(list.first, count - list.visible_rows);
    if (list.highlighted >= count) list.highlighted = 0;
    if (list.highlighted < list.first or list.highlighted >= list.first + list.visible_rows) list.first = @min(list.highlighted, count - list.visible_rows);
    const width = @min(max_width, limits.width);
    const height = @as(i32, @intCast(list.visible_rows)) * font.height;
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
    if (at == list.highlighted) canvas.fill(line, theme.selection);
    return .{ .entry = at, .line = line, .left = line.x + widgets.textInset(font), .highlighted = at == list.highlighted };
}

pub fn frame(list: *const MenuList, canvas: *Canvas) void {
    canvas.outline(list.box, theme.edge);
}
