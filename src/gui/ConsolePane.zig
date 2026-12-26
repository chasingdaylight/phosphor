//! Draws the command window: the output, the line being typed and,
//! right below the cursor, what could come next.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Console = @import("../console/Console.zig");
const lines = @import("lines.zig");
const theme = @import("theme.zig");

const ConsolePane = @This();

const prompt = "> ";
/// Entries of the list shown at once.
const list_rows = 10;
/// Characters across the list.
const list_least = 24;
const list_most = 48;
const max_scroll = 100_000;

box: Box,
font: Canvas.Font,
gap: i32,
/// Rows of output scrolled back.
scroll: usize = 0,
/// Where the list was drawn last, and its first entry.
list: Box = .{},
first: usize = 0,

const Output = struct {
    console: *const Console,

    pub fn len(output: Output) usize {
        return output.console.output.items.len;
    }

    pub fn get(output: Output, index: usize) lines.Line {
        const line = output.console.output.items[index];
        return .{ .text = line.text, .color = switch (line.kind) {
            .command => theme.faint,
            .answer => theme.text,
            .problem => theme.problem,
        } };
    }
};

fn columns(pane: *const ConsolePane) usize {
    return @intCast(@max(1, @divTrunc(pane.box.width - 2 * pane.gap, pane.font.width)));
}

/// The list entry at a point.
pub fn at(pane: *const ConsolePane, console: *const Console, x: i32, y: i32) ?usize {
    if (!pane.list.holds(x, y)) return null;
    const index = pane.first + @as(usize, @intCast(@divTrunc(y - pane.list.y, pane.font.height)));
    return if (index < console.items().len) index else null;
}

pub fn wheel(pane: *ConsolePane, console: *Console, x: i32, y: i32, by: i32) void {
    if (pane.list.holds(x, y)) return console.select(-by);
    const all = lines.count(Output{ .console = console }, pane.columns(), max_scroll);
    const to = @as(i64, @intCast(pane.scroll)) + by;
    pane.scroll = @intCast(std.math.clamp(to, 0, @as(i64, @intCast(all -| 1))));
}

pub fn draw(pane: *ConsolePane, canvas: *Canvas, console: *const Console, blink_on: bool) void {
    const font = pane.font;
    canvas.fill(pane.box, theme.background);
    canvas.fill(.{ .x = pane.box.x, .y = pane.box.y, .width = pane.box.width, .height = 1 }, theme.edge);
    const inner = pane.box.inset(pane.gap);
    canvas.text(font, inner.x, inner.y, inner, theme.faint, "COMMANDS");
    const top = inner.y + font.height + pane.gap;
    const rows: usize = @intCast(@max(1, @divTrunc(inner.bottom() - top, font.height)));
    const items = console.items();
    const hint = console.hint();
    const open = items.len > 0 or hint.len > 0;

    // The typed line follows the output, but leaves room for the list.
    const kept: usize = if (open) @min(list_rows + 1, rows - 1) else 0;
    const output: Output = .{ .console = console };
    const above = lines.count(output, pane.columns(), rows - 1 - kept);
    const line_y = top + @as(i32, @intCast(above)) * font.height;
    lines.draw(canvas, font, .{ .x = inner.x, .y = top, .width = inner.width, .height = line_y - top }, output, pane.scroll);

    // A long line is shown around its cursor.
    const wide = pane.columns() -| (prompt.len + 1);
    const from = console.cursor -| wide;
    const left = inner.x + @as(i32, prompt.len) * font.width;
    canvas.text(font, inner.x, line_y, inner, theme.phosphor, prompt);
    canvas.text(font, left, line_y, inner, theme.phosphor, console.line.items[from..]);
    if (blink_on) {
        const x = left + @as(i32, @intCast(console.cursor - from)) * font.width;
        canvas.fill(.{ .x = x, .y = line_y, .width = @max(2, @divTrunc(font.width, 6)), .height = font.height }, theme.phosphor);
    }
    pane.list = .{};
    if (open) pane.drawList(canvas, console, left + @as(i32, @intCast(@max(console.found.start, from) - from)) * font.width, line_y + font.height, inner);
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
    if (console.selected < pane.first) pane.first = console.selected;
    if (console.selected >= pane.first + shown) pane.first = console.selected + 1 - shown;
    pane.first = @min(pane.first, items.len - shown);
    const start = @max(inner.x, @min(x, inner.right() - width));
    const whole: Box = .{ .x = start, .y = y, .width = width, .height = @as(i32, @intCast(shown + hint_rows)) * font.height };
    canvas.fill(whole, theme.panel);
    for (items[pane.first..][0..shown], pane.first..) |item, index| {
        const row: Box = .{ .x = start, .y = y + @as(i32, @intCast(index - pane.first)) * font.height, .width = width, .height = font.height };
        const selected = index == console.selected;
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
        const words = if (hint.len > 0) hint else std.mem.print(&buffer, "{d} of {d}", .{ console.selected + 1, items.len }) catch "";
        canvas.text(font, start + font.width, pane.list.bottom(), whole, theme.faint, words);
    }
    canvas.outline(whole, theme.edge);
}
