//! Lines of text that fill a box from the bottom up, wrapped at blanks, with
//! scrolling and selection for copying. A source of lines has `len()` and
//! `get(index) Line`. A blank at a break is in no row, but it is still
//! selected and copied with the text around it.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const text_rows = @import("text_rows.zig");
const theme = @import("theme.zig");
const tree_lines = @import("tree_lines.zig");
const rows_at_once = @import("../constants/scrollback.zig").rows_at_once;

const TextView = @This();

pub const Line = struct {
    color: Canvas.Color,
    text: []const u8,
    /// Bytes of the text to draw in bold, from and to; none if empty.
    bold: [2]usize = .{ 0, 0 },
};

/// A place between two characters.
const Place = struct {
    line: usize,
    byte: usize,

    fn before(place: Place, other: Place) bool {
        return if (place.line == other.line) place.byte < other.byte else place.line < other.line;
    }
};

const Row = struct { line: usize, start: usize, end: usize };

/// What the mouse holds.
const DragTarget = enum { nothing, text, bar };

font: Canvas.Font,
/// As wide as `font`; without it, nothing is bold.
bold: ?Canvas.Font = null,
/// Where the rows were last drawn, and the scroll bar right of them.
box: Box = .{},
bar: Box = .{},
/// Rows scrolled back.
scroll: usize = 0,
/// Lines kept for scrolling back.
limit: usize = std.math.maxInt(usize),
/// Number of lines when last drawn.
last_line_count: usize = 0,
/// Start and present end of the selection.
from: Place = .{ .line = 0, .byte = 0 },
to: Place = .{ .line = 0, .byte = 0 },
drag_target: DragTarget = .nothing,

fn columnsOf(view: *const TextView) usize {
    return @intCast(@max(1, @divTrunc(view.box.width, view.font.width)));
}

fn visibleRows(view: *const TextView) usize {
    return @intCast(@max(0, @divTrunc(view.box.height, view.font.height)));
}

/// The oldest line kept.
fn firstKept(view: *const TextView, source: anytype) usize {
    return source.len() -| view.limit;
}

/// Iterates over the rows from the newest up.
fn Rows(comptime Source: type) type {
    return struct {
        source: Source,
        columns: usize,
        first: usize,
        line: usize,
        /// Rows of the line that are still to come.
        part: usize = 0,
        /// The rows of the line from `base` on, as far as they are known.
        spans: [rows_at_once]text_rows.Span = undefined,
        base: usize = 0,

        fn next(rows: *@This()) ?Row {
            if (rows.part == 0) {
                if (rows.line <= rows.first) return null;
                rows.line -= 1;
                rows.part = text_rows.count(rows.source.get(rows.line).text, rows.columns);
                rows.base = rows.part;
            }
            rows.part -= 1;
            if (rows.part < rows.base) {
                rows.base = rows.part -| (rows.spans.len - 1);
                _ = text_rows.fill(rows.source.get(rows.line).text, rows.columns, rows.base, &rows.spans);
            }
            const span = rows.spans[rows.part - rows.base];
            return .{ .line = rows.line, .start = span.start, .end = span.end };
        }
    };
}

fn rowsFrom(view: *const TextView, source: anytype) Rows(@TypeOf(source)) {
    return .{ .source = source, .columns = view.columnsOf(), .first = view.firstKept(source), .line = source.len() };
}

/// Rows that the lines take at this `width`, up to `max_rows`.
pub fn count(view: *const TextView, source: anytype, width: i32, max_rows: usize) usize {
    const columns: usize = @intCast(@max(1, @divTrunc(width, view.font.width)));
    var rows: usize = 0;
    var line = source.len();
    while (line > view.firstKept(source) and rows < max_rows) {
        line -= 1;
        rows += text_rows.count(source.get(line).text, columns);
    }
    return @min(rows, max_rows);
}

fn total(view: *const TextView, source: anytype) usize {
    return view.count(source, view.box.width, std.math.maxInt(usize));
}

/// Up is positive.
pub fn scrollBy(view: *TextView, source: anytype, rows: i64) void {
    view.scrollWithin(view.total(source), rows);
}

fn scrollWithin(view: *TextView, total_rows: usize, rows: i64) void {
    const max_scroll: i64 = @intCast(total_rows -| view.visibleRows());
    view.scroll = @intCast(std.math.clamp(@as(i64, @intCast(view.scroll)) + rows, 0, max_scroll));
}

/// Up is positive.
pub fn page(view: *TextView, source: anytype, pages: i64) void {
    view.scrollBy(source, pages * @as(i64, @intCast(@max(view.visibleRows(), 2) - 1)));
}

/// Draws the rows into `box`, and the scroll bar into `bar` if not all fit.
pub fn draw(view: *TextView, canvas: *Canvas, box: Box, bar: Box, source: anytype) void {
    view.box = box;
    view.bar = bar;
    // Text that was scrolled back to stays in place.
    if (view.scroll > 0) for (@min(view.last_line_count, source.len())..source.len()) |line| {
        view.scroll += text_rows.count(source.get(line).text, view.columnsOf());
    };
    if (source.len() < view.last_line_count) view.clear();
    view.last_line_count = source.len();
    // Counted once for each picture.
    const total_rows = view.total(source);
    view.scrollWithin(total_rows, 0);

    const font = view.font;
    var rows = view.rowsFrom(source);
    for (0..view.scroll) |_| _ = rows.next();
    var y = box.bottom();
    for (0..view.visibleRows()) |_| {
        const row = rows.next() orelse break;
        y -= font.height;
        const line = source.get(row.line);
        if (view.selectedIn(row)) |it| canvas.fill(.{
            .x = box.x + @as(i32, @intCast(it[0] - row.start)) * font.width,
            .y = y,
            .width = @max(@as(i32, @intCast(it[1] - it[0])) * font.width, @divTrunc(font.width, 2)),
            .height = font.height,
        }, theme.selection);
        canvas.text(font, box.x, y, box, line.color, line.text[row.start..row.end]);
        const from = @max(line.bold[0], row.start);
        const to = @min(line.bold[1], row.end);
        // Over the same letters, which are no wider.
        if (view.bold) |bold| if (from < to) canvas.text(bold, box.x + @as(i32, @intCast(from - row.start)) * font.width, y, box, line.color, line.text[from..to]);
    }
    if (view.thumbOf(total_rows)) |thumb_box| {
        canvas.fill(bar, theme.panel);
        canvas.fill(thumb_box, if (view.drag_target == .bar) theme.faint else theme.edge);
    }
}

/// The part of the bar that shows the scroll position; null if all rows fit.
fn thumb(view: *const TextView, source: anytype) ?Box {
    return view.thumbOf(view.total(source));
}

fn thumbOf(view: *const TextView, total_rows: usize) ?Box {
    const visible_rows = view.visibleRows();
    if (total_rows <= visible_rows or view.bar.height <= 0) return null;
    const bar_height: f64 = @floatFromInt(view.bar.height);
    const thumb_height = @min(bar_height, @max(@as(f64, @floatFromInt(view.font.height)), bar_height * @as(f64, @floatFromInt(visible_rows)) / @as(f64, @floatFromInt(total_rows))));
    const position = @as(f64, @floatFromInt(view.scroll)) / @as(f64, @floatFromInt(total_rows - visible_rows));
    return .{ .x = view.bar.x, .y = view.bar.y + @as(i32, @intFromFloat((bar_height - thumb_height) * (1 - position))), .width = view.bar.width, .height = @intFromFloat(thumb_height) };
}

fn dragBar(view: *TextView, source: anytype, y: i32) void {
    const thumb_box = view.thumb(source) orelse return;
    const track_length: f64 = @floatFromInt(@max(view.bar.height - thumb_box.height, 1));
    const down = @as(f64, @floatFromInt(y - view.bar.y - @divTrunc(thumb_box.height, 2))) / track_length;
    const max_scroll: f64 = @floatFromInt(view.total(source) - view.visibleRows());
    view.scroll = @intFromFloat(@round(max_scroll * (1 - std.math.clamp(down, 0, 1))));
}

/// The place nearest to a point; null if there are no rows.
fn placeAt(view: *const TextView, source: anytype, x: i32, y: i32) ?Place {
    const visible_rows = view.visibleRows();
    if (visible_rows == 0) return null;
    const up = std.math.clamp(@divFloor(view.box.bottom() - 1 - y, view.font.height), 0, @as(i32, @intCast(visible_rows - 1)));
    var rows = view.rowsFrom(source);
    var found: ?Row = null;
    for (0..view.scroll + @as(usize, @intCast(up)) + 1) |_| found = rows.next() orelse break;
    const row = found orelse return null;
    const across = @divFloor(x - view.box.x + @divTrunc(view.font.width, 2), view.font.width);
    return .{ .line = row.line, .byte = @min(row.start + @as(usize, @intCast(@max(across, 0))), row.end) };
}

/// The mouse button went down: takes the bar or begins a selection. False if
/// the point is on neither.
pub fn press(view: *TextView, source: anytype, x: i32, y: i32) bool {
    if (view.bar.contains(x, y) and view.thumb(source) != null) {
        view.drag_target = .bar;
        view.dragBar(source, y);
        return true;
    }
    view.clear();
    if (!view.box.contains(x, y)) return false;
    view.from = view.placeAt(source, x, y) orelse return false;
    view.to = view.from;
    view.drag_target = .text;
    return true;
}

/// The mouse moved with the button down. Outside the box, the text scrolls by
/// one row each time.
pub fn drag(view: *TextView, source: anytype, x: i32, y: i32) void {
    switch (view.drag_target) {
        .nothing => {},
        .bar => view.dragBar(source, y),
        .text => {
            if (y < view.box.y) view.scrollBy(source, 1);
            if (y >= view.box.bottom()) view.scrollBy(source, -1);
            view.to = view.placeAt(source, x, y) orelse return;
        },
    }
}

pub fn clear(view: *TextView) void {
    view.to = view.from;
}

pub fn selectAll(view: *TextView, source: anytype) void {
    if (source.len() == 0) return;
    const last = source.len() - 1;
    view.from = .{ .line = view.firstKept(source), .byte = 0 };
    view.to = .{ .line = last, .byte = source.get(last).text.len };
}

fn selectionRange(view: *const TextView) ?[2]Place {
    if (view.from.before(view.to)) return .{ view.from, view.to };
    if (view.to.before(view.from)) return .{ view.to, view.from };
    return null;
}

/// The selected part of a line.
fn within(selected: [2]Place, line: usize, length: usize) ?[2]usize {
    if (line < selected[0].line or line > selected[1].line) return null;
    return .{
        if (line == selected[0].line) selected[0].byte else 0,
        if (line == selected[1].line) selected[1].byte else length,
    };
}

fn selectedIn(view: *const TextView, row: Row) ?[2]usize {
    const part = within(view.selectionRange() orelse return null, row.line, std.math.maxInt(usize)) orelse return null;
    if (part[1] < row.start or part[0] > row.end) return null;
    const found: [2]usize = .{ @max(part[0], row.start), @min(part[1], row.end) };
    // An empty line within the selection is shown too.
    return if (found[0] < found[1] or row.start == row.end) found else null;
}

/// The selection, which the caller frees; null if there is none. A wrapped
/// line stays one line.
pub fn copy(view: *const TextView, gpa: std.mem.Allocator, source: anytype) error{OutOfMemory}!?[]u8 {
    const selected = view.selectionRange() orelse return null;
    if (selected[1].line >= source.len()) return null;
    var text: std.ArrayList(u8) = .empty;
    errdefer text.deinit(gpa);
    for (selected[0].line..selected[1].line + 1) |line| {
        const line_text = source.get(line).text;
        const part = within(selected, line, line_text.len).?;
        if (line > selected[0].line) try text.appendSlice(gpa, "\r\n");
        for (line_text[part[0]..part[1]]) |char| try text.append(gpa, tree_lines.plain(char));
    }
    return try text.toOwnedSlice(gpa);
}
