//! One line of text being edited, as in a dialog field.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const Key = @import("../console/Console.zig").Key;

const ValueField = @This();

pub const max_length = 63;

buffer: [max_length + 1]u8 = undefined,
length: usize = 0,
cursor: usize = 0,
/// The other end of the selection.
mark: usize = 0,
/// The first visible character.
first_visible: usize = 0,

/// Starts with all of it selected.
pub fn init(input: []const u8) ValueField {
    var field: ValueField = .{};
    field.insert(input);
    field.selectAll();
    return field;
}

pub fn text(field: *const ValueField) []const u8 {
    return field.buffer[0..field.length];
}

fn selectionRange(field: *const ValueField) [2]usize {
    return .{ @min(field.cursor, field.mark), @max(field.cursor, field.mark) };
}

pub fn selected(field: *const ValueField) []const u8 {
    const from, const to = field.selectionRange();
    return field.buffer[from..to];
}

pub fn selectAll(field: *ValueField) void {
    field.mark = 0;
    field.cursor = field.length;
}

/// Replaces the selection. Anything but plain characters is left out.
pub fn insert(field: *ValueField, input: []const u8) void {
    field.remove();
    for (input) |char| {
        if (field.length == max_length) return;
        if (!std.ascii.isPrint(char)) continue;
        @memmove(field.buffer[field.cursor + 1 .. field.length + 1], field.buffer[field.cursor..field.length]);
        field.buffer[field.cursor] = char;
        field.length += 1;
        field.cursor += 1;
        field.mark = field.cursor;
    }
}

/// Removes the selection.
pub fn remove(field: *ValueField) void {
    const from, const to = field.selectionRange();
    @memmove(field.buffer[from .. from + field.length - to], field.buffer[to..field.length]);
    field.length -= to - from;
    field.cursor = from;
    field.mark = from;
}

/// Moves to a character, selecting what is passed if `extend`.
pub fn point(field: *ValueField, place: usize, extend: bool) void {
    field.cursor = @min(place, field.length);
    if (!extend) field.mark = field.cursor;
}

pub fn press(field: *ValueField, key: Key, extend: bool) void {
    const from, const to = field.selectionRange();
    const has_selection = from != to;
    switch (key) {
        .left => field.point(if (has_selection and !extend) from else field.cursor -| 1, extend),
        .right => field.point(if (has_selection and !extend) to else field.cursor + 1, extend),
        .home => field.point(0, extend),
        .end => field.point(field.length, extend),
        .backspace => {
            if (!has_selection) field.mark = field.cursor -| 1;
            field.remove();
        },
        .delete => {
            if (!has_selection) field.mark = @min(field.cursor + 1, field.length);
            field.remove();
        },
        .up, .down, .page_up, .page_down, .tab, .enter, .escape => {},
    }
}

/// The character nearest to a point.
pub fn nearestChar(field: *const ValueField, font: Canvas.Font, box: Box, x: i32) usize {
    return field.first_visible + @as(usize, @intCast(@max(0, @divFloor(x - box.x + @divTrunc(font.width, 2), font.width))));
}

pub fn draw(field: *ValueField, canvas: *Canvas, font: Canvas.Font, box: Box, color: Canvas.Color, cursor_on: bool) void {
    const visible_chars: usize = @intCast(@max(1, @divTrunc(box.width - 2, font.width)));
    // Keeps the cursor in sight and wastes no room.
    if (field.cursor < field.first_visible) field.first_visible = field.cursor;
    if (field.cursor > field.first_visible + visible_chars) field.first_visible = field.cursor - visible_chars;
    field.first_visible = @min(field.first_visible, field.length -| visible_chars);
    const from, const to = field.selectionRange();
    const columnOf = struct {
        fn of(self: *const ValueField, face: Canvas.Font, area: Box, place: usize) i32 {
            return area.x + @as(i32, @intCast(place -| self.first_visible)) * face.width;
        }
    }.of;
    if (from != to) {
        const left = columnOf(field, font, box, from);
        const right = @min(columnOf(field, font, box, to), box.right());
        canvas.fill(.{ .x = left, .y = box.y, .width = right - left, .height = box.height }, theme.selection);
    }
    canvas.text(font, box.x, box.y, box, color, field.text()[field.first_visible..]);
    if (cursor_on) canvas.fill(.{ .x = columnOf(field, font, box, field.cursor), .y = box.y, .width = @max(2, @divTrunc(font.width, 6)), .height = box.height }, color);
}
