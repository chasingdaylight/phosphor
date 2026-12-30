//! Draws the command window: the output, the typed line, and the completion
//! list right below the cursor.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Console = @import("../console/Console.zig");
const TextView = @import("TextView.zig");
const clear = @import("pane.zig").clear;
const theme = @import("theme.zig");

const ConsolePane = @This();

const prompt = "> ";
/// Replaces the beginning of a folder name that is too long.
const left_out = "...";
/// List entries shown at once.
const list_rows = 10;
/// Least width of the list, in characters.
const list_least = 24;
const list_most = 48;

box: Box,
font: Canvas.Font,
gap: i32,
view: TextView,
/// Where the typed line was last drawn, and its first visible character.
line: Box = .{},
from: usize = 0,
/// Where the list was last drawn, and its first visible entry.
list: Box = .{},
first: usize = 0,

pub const Output = struct {
    console: *const Console,

    pub fn len(output: Output) usize {
        return output.console.output.items.len;
    }

    pub fn get(output: Output, index: usize) TextView.Line {
        const line = output.console.output.items[index];
        return .{ .text = line.text, .color = switch (line.kind) {
            .command => theme.faint,
            .answer => theme.text,
            .problem => theme.problem,
        } };
    }
};

pub fn columns(pane: *const ConsolePane) usize {
    return @intCast(@max(1, @divTrunc(pane.box.width - 2 * pane.gap, pane.font.width)));
}

/// The list entry at a point.
pub fn at(pane: *const ConsolePane, console: *const Console, x: i32, y: i32) ?usize {
    if (!pane.list.holds(x, y)) return null;
    const index = pane.first + @as(usize, @intCast(@divTrunc(y - pane.list.y, pane.font.height)));
    return if (index < console.items().len) index else null;
}

pub fn wheel(pane: *ConsolePane, console: *Console, x: i32, y: i32, by: i32) void {
    if (pane.list.holds(x, y)) return console.moveHighlight(-by);
    pane.view.scrollBy(Output{ .console = console }, by);
}

/// The character of the typed line nearest to a point, across the whole
/// width of the pane; null above and below the line.
pub fn charAt(pane: *const ConsolePane, x: i32, y: i32) ?usize {
    if (y < pane.line.y or y >= pane.line.bottom()) return null;
    return pane.charNear(x);
}

pub fn charNear(pane: *const ConsolePane, x: i32) usize {
    return pane.from + @as(usize, @intCast(@max(0, @divFloor(x - pane.line.x + @divTrunc(pane.font.width, 2), pane.font.width))));
}

pub fn draw(pane: *ConsolePane, canvas: *Canvas, console: *const Console, blink_on: bool) void {
    const font = pane.font;
    const inner = clear(canvas, pane.box, pane.gap, font);
    canvas.text(font, inner.x, inner.y, inner, theme.faint, "Commands");
    const top = inner.y + font.height + pane.gap;
    const rows: usize = @intCast(@max(1, @divTrunc(inner.bottom() - top, font.height)));
    const items = console.items();
    const hint = console.hint();
    const open = items.len > 0 or hint.len > 0;

    // The typed line follows the output but leaves room for the list.
    const kept: usize = if (open) @min(list_rows + 1, rows - 1) else 0;
    const output: Output = .{ .console = console };
    const above = pane.view.count(output, inner.width, rows - 1 - kept);
    const line_y = top + @as(i32, @intCast(above)) * font.height;
    pane.view.draw(canvas, .{ .x = inner.x, .y = top, .width = inner.width, .height = line_y - top }, pane.box.edgeBar(top, pane.gap), output);

    // Of a long line, the part around the cursor is shown.
    var buffer: [256]u8 = undefined;
    const folder = console.folder(&buffer);
    const room = pane.columns() / 2;
    const cut = folder.len > room;
    const kept_folder = if (cut) folder[folder.len - (room -| left_out.len) ..] else folder;
    const dots: []const u8 = if (cut) left_out else "";
    const before = dots.len + kept_folder.len;
    const wide = pane.columns() -| (before + prompt.len + 1);
    const from = console.cursor -| wide;
    const mark_x = inner.x + @as(i32, @intCast(before)) * font.width;
    const left = mark_x + @as(i32, prompt.len) * font.width;
    pane.line = .{ .x = left, .y = line_y, .width = inner.right() - left, .height = font.height };
    pane.from = from;
    if (console.selected()) |it| {
        const begins = @max(it[0], from);
        const x = left + @as(i32, @intCast(begins - from)) * font.width;
        const wide_part = @as(i32, @intCast(it[1] -| begins)) * font.width;
        canvas.fill(.{ .x = x, .y = line_y, .width = @min(wide_part, inner.right() - x), .height = font.height }, theme.selection);
    }
    canvas.text(font, inner.x, line_y, inner, theme.faint, dots);
    canvas.text(font, inner.x + @as(i32, @intCast(dots.len)) * font.width, line_y, inner, theme.faint, kept_folder);
    canvas.text(font, mark_x, line_y, inner, theme.phosphor, prompt);
    canvas.text(font, left, line_y, inner, theme.phosphor, console.line.items[from..]);
    if (blink_on) {
        const x = left + @as(i32, @intCast(console.cursor - from)) * font.width;
        canvas.fill(.{ .x = x, .y = line_y, .width = @max(2, @divTrunc(font.width, 6)), .height = font.height }, theme.phosphor);
    }
    pane.list = .{};
    if (open) pane.drawList(canvas, console, left + @as(i32, @intCast(@max(console.completion.start, from) - from)) * font.width, line_y + font.height, inner);
}

fn drawList(pane: *ConsolePane, canvas: *Canvas, console: *const Console, x: i32, y: i32, inner: Box) void {
    const font = pane.font;
    const items = console.items();
    const hint = console.hint();
    var widest: usize = @max(list_least, hint.len);
    for (items) |item| widest = @max(widest, item.label.len + 10);
    const width = @min(@as(i32, @intCast(@min(widest, @max(list_most, hint.len)) + 2)) * font.width, inner.width);
    const room: usize = @intCast(@max(0, @divTrunc(inner.bottom() - y, font.height)));
    const hint_rows: usize = @intFromBool(hint.len > 0 or items.len > list_rows);
    const shown = @min(items.len, list_rows, room -| hint_rows);
    const picked = console.highlighted_item orelse 0;
    if (picked < pane.first) pane.first = picked;
    if (picked >= pane.first + shown) pane.first = picked + 1 - shown;
    pane.first = @min(pane.first, items.len - shown);
    const start = @max(inner.x, @min(x, inner.right() - width));
    const whole: Box = .{ .x = start, .y = y, .width = width, .height = @as(i32, @intCast(shown + hint_rows)) * font.height };
    canvas.fill(whole, theme.panel);
    for (items[pane.first..][0..shown], pane.first..) |item, index| {
        const row: Box = .{ .x = start, .y = y + @as(i32, @intCast(index - pane.first)) * font.height, .width = width, .height = font.height };
        const selected = index == console.highlighted_item;
        if (selected) canvas.fill(row, theme.selection);
        const kind = @tagName(item.kind);
        const kind_x = row.right() - @as(i32, @intCast(kind.len + 1)) * font.width;
        canvas.text(font, kind_x, row.y, row, theme.faint, kind);
        const name: Box = .{ .x = row.x, .y = row.y, .width = kind_x - row.x - font.width, .height = row.height };
        canvas.text(font, row.x + font.width, row.y, name, if (selected) theme.phosphor else theme.text, item.label);
    }
    pane.list = .{ .x = start, .y = y, .width = width, .height = @as(i32, @intCast(shown)) * font.height };
    if (hint_rows > 0) {
        var buffer: [32]u8 = undefined;
        const words = if (hint.len > 0) hint else if (console.highlighted_item == null)
            std.mem.print(&buffer, "{d} in all", .{items.len}) catch ""
        else
            std.mem.print(&buffer, "{d} of {d}", .{ picked + 1, items.len }) catch "";
        canvas.text(font, start + font.width, pane.list.bottom(), whole, theme.faint, words);
    }
    canvas.outline(whole, theme.edge);
}
