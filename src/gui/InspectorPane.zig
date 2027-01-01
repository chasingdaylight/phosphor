//! The inspector pane, left of the command window: a choice of views and
//! the lines of the chosen one, which can be selected and copied.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const TextView = @import("TextView.zig");
const inspector_lines = @import("inspector_lines.zig");
const clear = @import("pane.zig").clear;
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const MenuList = @import("MenuList.zig");
const Player = @import("../show/Player.zig");

const InspectorPane = @This();

const title = "Inspector";
const kinds = std.enums.values(inspector_lines.Kind);
/// Columns of the choice: the longest name, the arrow, and room around them.
const choice_columns = blk: {
    var longest: usize = 0;
    for (std.enums.values(inspector_lines.Kind)) |kind| longest = @max(longest, indentOf(kind) + inspector_lines.nameOf(kind).len);
    break :blk longest + 4;
};

/// Columns that a view is indented by in the menu: one frame alone is below
/// `Frames`.
fn indentOf(kind: inspector_lines.Kind) usize {
    return if (inspector_lines.frameOf(kind) == null) 0 else 2;
}

box: Box,
font: Canvas.Font,
gap: i32,
view: TextView,
kind: inspector_lines.Kind = .playing,
/// Where the choice was last drawn, and its list while that is open.
choice: Box = .{},
list: ?MenuList = null,
lines: inspector_lines.Lines = .{},

pub const Source = struct {
    lines: *const inspector_lines.Lines,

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

pub fn draw(pane: *InspectorPane, canvas: *Canvas, player: *const Player, window_state: inspector_lines.WindowState) void {
    const font = pane.font;
    const inner = clear(canvas, pane.box, pane.gap, font);
    // The line between this pane and the command window.
    canvas.fill(.{ .x = pane.box.right() - 1, .y = pane.box.y, .width = 1, .height = pane.box.height }, theme.edge);
    const choice_width = @as(i32, choice_columns) * font.width;
    // The title gives way in a narrow pane.
    const show_title = (@as(i32, title.len) + 2) * font.width + choice_width <= inner.width;
    if (show_title) canvas.text(font, inner.x, inner.y, inner, theme.faint, title);
    const left = if (show_title) inner.x + (@as(i32, title.len) + 2) * font.width else inner.x;
    pane.choice = .{ .x = left, .y = inner.y, .width = @min(choice_width, inner.right() - left), .height = font.height };
    widgets.choice(canvas, font, pane.choice, inspector_lines.nameOf(pane.kind), .{ .fill = theme.background });

    const old_count = pane.lines.count;
    pane.lines.fill(pane.kind, player, window_state);
    // A selection would no longer be of the same lines.
    if (pane.lines.count != old_count) pane.view.clear();
    const top = inner.y + font.height + pane.gap;
    const visible_rows: usize = @intCast(@max(0, @divTrunc(inner.bottom() - top, font.height)));
    const rows: i32 = @intCast(pane.view.count(pane.source(), inner.width, visible_rows));
    pane.view.draw(canvas, .{ .x = inner.x, .y = top, .width = inner.width, .height = rows * font.height }, pane.box.edgeBar(top, pane.gap), pane.source());
    pane.drawList(canvas);
}

fn drawList(pane: *InspectorPane, canvas: *Canvas) void {
    const font = pane.font;
    const list = &(pane.list orelse return);
    // Inside the pane, and scrolled if that is too low.
    list.open(canvas, kinds.len, font, pane.choice, pane.box, pane.choice.width);
    for (0..list.visible_rows) |index| {
        const row = list.row(canvas, font, index);
        const kind = kinds[row.entry];
        canvas.text(font, row.left + @as(i32, @intCast(indentOf(kind))) * font.width, row.line.y, row.line, row.color(), inspector_lines.nameOf(kind));
    }
    list.frame(canvas);
}

/// The mouse button went down. True if the choice or its list took it.
pub fn press(pane: *InspectorPane, x: i32, y: i32) bool {
    if (pane.list) |*list| {
        if (list.hover(kinds.len, x, y)) pane.show(kinds[list.highlighted]);
        pane.list = null;
        return true;
    }
    if (!pane.choice.contains(x, y)) return false;
    pane.list = .{ .highlighted = @backingInt(pane.kind) };
    return true;
}

/// The mouse moved. True if another entry of the open list is under it.
pub fn hover(pane: *InspectorPane, x: i32, y: i32) bool {
    const list = &(pane.list orelse return false);
    const old_highlight = list.highlighted;
    return list.hover(kinds.len, x, y) and list.highlighted != old_highlight;
}

/// Changes the view; its text starts unselected and at the end.
pub fn show(pane: *InspectorPane, kind: inspector_lines.Kind) void {
    if (kind == pane.kind) return;
    pane.kind = kind;
    pane.view = .{ .font = pane.font, .bold = pane.view.bold, .limit = pane.view.limit };
    pane.lines.count = 0;
}
