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
const ellipsis = "...";
/// List entries shown at once.
const list_rows = 10;
/// Least width of the list, in characters.
const list_min_width = 24;
const list_max_width = 48;

box: Box,
font: Canvas.Font,
gap: i32,
view: TextView,
/// Where the typed line was last drawn, and its first visible character.
line: Box = .{},
first_visible: usize = 0,
/// Where the list was last drawn, and its first visible entry.
list: Box = .{},
first_entry: usize = 0,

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
    if (!pane.list.contains(x, y)) return null;
    const index = pane.first_entry + @as(usize, @intCast(@divTrunc(y - pane.list.y, pane.font.height)));
    return if (index < console.items().len) index else null;
}

pub fn wheel(pane: *ConsolePane, console: *Console, x: i32, y: i32, lines: i32) void {
    if (pane.list.contains(x, y)) return console.moveHighlight(-lines);
    pane.view.scrollBy(Output{ .console = console }, lines);
}

/// The character of the typed line nearest to a point, across the whole
/// width of the pane; null above and below the line.
pub fn charAt(pane: *const ConsolePane, x: i32, y: i32) ?usize {
    if (y < pane.line.y or y >= pane.line.bottom()) return null;
    return pane.charNear(x);
}

pub fn charNear(pane: *const ConsolePane, x: i32) usize {
    return pane.first_visible + @as(usize, @intCast(@max(0, @divFloor(x - pane.line.x + @divTrunc(pane.font.width, 2), pane.font.width))));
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
    const list_rows_kept: usize = if (open) @min(list_rows + 1, rows - 1) else 0;
    const output: Output = .{ .console = console };
    const output_rows = pane.view.count(output, inner.width, rows - 1 - list_rows_kept);
    const line_y = top + @as(i32, @intCast(output_rows)) * font.height;
    pane.view.draw(canvas, .{ .x = inner.x, .y = top, .width = inner.width, .height = line_y - top }, pane.box.edgeBar(top, pane.gap), output);

    // Of a long line, the part around the cursor is shown.
    var buffer: [256]u8 = undefined;
    const folder = console.folder(&buffer);
    const max_folder = pane.columns() / 2;
    const shortened = folder.len > max_folder;
    const shown_folder = if (shortened) folder[folder.len - (max_folder -| ellipsis.len) ..] else folder;
    const prefix: []const u8 = if (shortened) ellipsis else "";
    const prefix_columns = prefix.len + shown_folder.len;
    const visible_columns = pane.columns() -| (prefix_columns + prompt.len + 1);
    const first_visible = console.cursor -| visible_columns;
    const mark_x = inner.x + @as(i32, @intCast(prefix_columns)) * font.width;
    const left = mark_x + @as(i32, prompt.len) * font.width;
    pane.line = .{ .x = left, .y = line_y, .width = inner.right() - left, .height = font.height };
    pane.first_visible = first_visible;
    if (console.selected()) |it| {
        const selection_start = @max(it[0], first_visible);
        const x = left + @as(i32, @intCast(selection_start - first_visible)) * font.width;
        const selection_width = @as(i32, @intCast(it[1] -| selection_start)) * font.width;
        canvas.fill(.{ .x = x, .y = line_y, .width = @min(selection_width, inner.right() - x), .height = font.height }, theme.selection);
    }
    canvas.text(font, inner.x, line_y, inner, theme.faint, prefix);
    canvas.text(font, inner.x + @as(i32, @intCast(prefix.len)) * font.width, line_y, inner, theme.faint, shown_folder);
    canvas.text(font, mark_x, line_y, inner, theme.phosphor, prompt);
    canvas.text(font, left, line_y, inner, theme.phosphor, console.line.items[first_visible..]);
    if (blink_on) {
        const x = left + @as(i32, @intCast(console.cursor - first_visible)) * font.width;
        canvas.fill(.{ .x = x, .y = line_y, .width = @max(2, @divTrunc(font.width, 6)), .height = font.height }, theme.phosphor);
    }
    pane.list = .{};
    if (open) pane.drawList(canvas, console, left + @as(i32, @intCast(@max(console.completion.start, first_visible) - first_visible)) * font.width, line_y + font.height, inner);
}

fn drawList(pane: *ConsolePane, canvas: *Canvas, console: *const Console, x: i32, y: i32, inner: Box) void {
    const font = pane.font;
    const items = console.items();
    const hint = console.hint();
    var widest: usize = @max(list_min_width, hint.len);
    for (items) |item| widest = @max(widest, item.label.len + 10);
    const width = @min(@as(i32, @intCast(@min(widest, @max(list_max_width, hint.len)) + 2)) * font.width, inner.width);
    const rows_below: usize = @intCast(@max(0, @divTrunc(inner.bottom() - y, font.height)));
    const hint_rows: usize = @intFromBool(hint.len > 0 or items.len > list_rows);
    const visible_count = @min(items.len, list_rows, rows_below -| hint_rows);
    const picked = console.highlighted_item orelse 0;
    if (picked < pane.first_entry) pane.first_entry = picked;
    if (picked >= pane.first_entry + visible_count) pane.first_entry = picked + 1 - visible_count;
    pane.first_entry = @min(pane.first_entry, items.len - visible_count);
    const start = @max(inner.x, @min(x, inner.right() - width));
    const frame: Box = .{ .x = start, .y = y, .width = width, .height = @as(i32, @intCast(visible_count + hint_rows)) * font.height };
    canvas.fill(frame, theme.panel);
    for (items[pane.first_entry..][0..visible_count], pane.first_entry..) |item, index| {
        const row: Box = .{ .x = start, .y = y + @as(i32, @intCast(index - pane.first_entry)) * font.height, .width = width, .height = font.height };
        const selected = index == console.highlighted_item;
        if (selected) canvas.fill(row, theme.selection);
        const kind = @tagName(item.kind);
        const kind_x = row.right() - @as(i32, @intCast(kind.len + 1)) * font.width;
        canvas.text(font, kind_x, row.y, row, theme.faint, kind);
        const name: Box = .{ .x = row.x, .y = row.y, .width = kind_x - row.x - font.width, .height = row.height };
        canvas.text(font, row.x + font.width, row.y, name, if (selected) theme.phosphor else theme.text, item.label);
    }
    pane.list = .{ .x = start, .y = y, .width = width, .height = @as(i32, @intCast(visible_count)) * font.height };
    if (hint_rows > 0) {
        var buffer: [32]u8 = undefined;
        const footer = if (hint.len > 0) hint else if (console.highlighted_item == null)
            std.mem.print(&buffer, "{d} in all", .{items.len}) catch ""
        else
            std.mem.print(&buffer, "{d} of {d}", .{ picked + 1, items.len }) catch "";
        canvas.text(font, start + font.width, pane.list.bottom(), frame, theme.faint, footer);
    }
    canvas.outline(frame, theme.edge);
}
