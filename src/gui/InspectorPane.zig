//! The inspector pane, left of the command window: a choice of views and
//! the lines of the chosen one, which can be selected and copied.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const TextView = @import("TextView.zig");
const inspector = @import("inspector_lines.zig");
const clear = @import("pane.zig").clear;
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const MenuList = @import("MenuList.zig");
const Player = @import("../show/Player.zig");

const InspectorPane = @This();

const title = "Inspector";
const kinds = std.enums.values(inspector.Kind);
/// Columns of the choice: the longest name, the arrow, and room around them.
const choice_columns = blk: {
    var longest: usize = 0;
    for (std.enums.values(inspector.Kind)) |kind| longest = @max(longest, indentOf(kind) + inspector.nameOf(kind).len);
    break :blk longest + 4;
};

/// Columns that a view is indented by in the menu: one frame alone is below
/// `Frames`.
fn indentOf(kind: inspector.Kind) usize {
    return if (inspector.frameOf(kind) == null) 0 else 2;
}

box: Box,
font: Canvas.Font,
gap: i32,
view: TextView,
kind: inspector.Kind = .playing,
/// Where the choice was last drawn, and its list while that is open.
choice: Box = .{},
list: ?MenuList = null,
lines: inspector.Lines = .{},

pub const Source = struct {
    lines: *const inspector.Lines,

    pub fn len(it: Source) usize {
        return it.lines.count;
    }

    pub fn get(it: Source, index: usize) TextView.Line {
        return .{ .text = it.lines.get(index), .color = if (it.lines.isFaint(index)) theme.faint else theme.text, .bold = it.lines.boldOf(index) };
    }
};

pub fn source(pane: *const InspectorPane) Source {
    return .{ .lines = &pane.lines };
}

pub fn draw(pane: *InspectorPane, canvas: *Canvas, player: *const Player, facts: inspector.Facts) void {
    const font = pane.font;
    const inner = clear(canvas, pane.box, pane.gap, font);
    // The line between this pane and the command window.
    canvas.fill(.{ .x = pane.box.right() - 1, .y = pane.box.y, .width = 1, .height = pane.box.height }, theme.edge);
    const wide = @as(i32, choice_columns) * font.width;
    // The title gives way in a narrow pane.
    const titled = (@as(i32, title.len) + 2) * font.width + wide <= inner.width;
    if (titled) canvas.text(font, inner.x, inner.y, inner, theme.faint, title);
    const left = if (titled) inner.x + (@as(i32, title.len) + 2) * font.width else inner.x;
    pane.choice = .{ .x = left, .y = inner.y, .width = @min(wide, inner.right() - left), .height = font.height };
    widgets.choice(canvas, font, pane.choice, inspector.nameOf(pane.kind), .{ .fill = theme.background });

    const before = pane.lines.count;
    pane.lines.fill(pane.kind, player, facts);
    // A selection would no longer be of the same lines.
    if (pane.lines.count != before) pane.view.clear();
    const top = inner.y + font.height + pane.gap;
    const room: usize = @intCast(@max(0, @divTrunc(inner.bottom() - top, font.height)));
    const rows: i32 = @intCast(pane.view.count(pane.source(), inner.width, room));
    pane.view.draw(canvas, .{ .x = inner.x, .y = top, .width = inner.width, .height = rows * font.height }, pane.box.edgeBar(top, pane.gap), pane.source());
    pane.drawList(canvas);
}

fn drawList(pane: *InspectorPane, canvas: *Canvas) void {
    const font = pane.font;
    const list = &(pane.list orelse return);
    // Inside the pane, and scrolled if that is too low.
    list.open(canvas, kinds.len, font, pane.choice, pane.box, pane.choice.width);
    for (0..list.room) |index| {
        const row = list.row(canvas, font, index);
        const kind = kinds[row.at];
        canvas.text(font, row.left + @as(i32, @intCast(indentOf(kind))) * font.width, row.line.y, row.line, row.color(), inspector.nameOf(kind));
    }
    list.frame(canvas);
}

/// The mouse button went down. True if the choice or its list took it.
pub fn press(pane: *InspectorPane, x: i32, y: i32) bool {
    if (pane.list) |*list| {
        if (list.hover(kinds.len, x, y)) pane.show(kinds[list.picked]);
        pane.list = null;
        return true;
    }
    if (!pane.choice.holds(x, y)) return false;
    pane.list = .{ .picked = @backingInt(pane.kind) };
    return true;
}

/// The mouse moved. True if another entry of the open list is under it.
pub fn hover(pane: *InspectorPane, x: i32, y: i32) bool {
    const list = &(pane.list orelse return false);
    const before = list.picked;
    return list.hover(kinds.len, x, y) and list.picked != before;
}

/// Changes the view; its text starts unselected and at the end.
pub fn show(pane: *InspectorPane, kind: inspector.Kind) void {
    if (kind == pane.kind) return;
    pane.kind = kind;
    pane.view = .{ .font = pane.font, .bold = pane.view.bold, .limit = pane.view.limit };
    pane.lines.count = 0;
}
