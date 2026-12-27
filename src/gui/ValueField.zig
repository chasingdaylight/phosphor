//! One line of text that is being changed, as in the field of a dialog.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const Key = @import("../console/Console.zig").Key;

const ValueField = @This();

const most = 63;

buffer: [most + 1]u8 = undefined,
length: usize = 0,
cursor: usize = 0,
/// The other end of what is selected.
mark: usize = 0,
/// The first character shown.
from: usize = 0,

/// With all of it selected.
pub fn init(words: []const u8) ValueField {
    var field: ValueField = .{};
    field.insert(words);
    field.selectAll();
    return field;
}

pub fn text(field: *const ValueField) []const u8 {
    return field.buffer[0..field.length];
}

fn ends(field: *const ValueField) [2]usize {
    return .{ @min(field.cursor, field.mark), @max(field.cursor, field.mark) };
}

pub fn selected(field: *const ValueField) []const u8 {
    const from, const to = field.ends();
    return field.buffer[from..to];
}

pub fn selectAll(field: *ValueField) void {
    field.mark = 0;
    field.cursor = field.length;
}

/// In place of what is selected. What is no plain character is left out.
pub fn insert(field: *ValueField, words: []const u8) void {
    field.remove();
    for (words) |char| {
        if (field.length == most) return;
        if (!std.ascii.isPrint(char)) continue;
        @memmove(field.buffer[field.cursor + 1 .. field.length + 1], field.buffer[field.cursor..field.length]);
        field.buffer[field.cursor] = char;
        field.length += 1;
        field.cursor += 1;
        field.mark = field.cursor;
    }
}

/// Takes away what is selected.
pub fn remove(field: *ValueField) void {
    const from, const to = field.ends();
    @memmove(field.buffer[from .. from + field.length - to], field.buffer[to..field.length]);
    field.length -= to - from;
    field.cursor = from;
    field.mark = from;
}

/// Goes to a character; what is passed is selected if `extend`.
pub fn point(field: *ValueField, place: usize, extend: bool) void {
    field.cursor = @min(place, field.length);
    if (!extend) field.mark = field.cursor;
}

pub fn press(field: *ValueField, key: Key, extend: bool) void {
    const from, const to = field.ends();
    const some = from != to;
    switch (key) {
        .left => field.point(if (some and !extend) from else field.cursor -| 1, extend),
        .right => field.point(if (some and !extend) to else field.cursor + 1, extend),
        .home => field.point(0, extend),
        .end => field.point(field.length, extend),
        .backspace => {
            if (!some) field.mark = field.cursor -| 1;
            field.remove();
        },
        .delete => {
            if (!some) field.mark = @min(field.cursor + 1, field.length);
            field.remove();
        },
        .up, .down, .page_up, .page_down, .tab, .enter, .escape => {},
    }
}

/// The character nearest to a point.
pub fn near(field: *const ValueField, font: Canvas.Font, box: Box, x: i32) usize {
    return field.from + @as(usize, @intCast(@max(0, @divFloor(x - box.x + @divTrunc(font.width, 2), font.width))));
}

pub fn draw(field: *ValueField, canvas: *Canvas, font: Canvas.Font, box: Box, color: Canvas.Color, cursor_on: bool) void {
    const room: usize = @intCast(@max(1, @divTrunc(box.width - 2, font.width)));
    // The cursor stays in sight, and no room is wasted.
    if (field.cursor < field.from) field.from = field.cursor;
    if (field.cursor > field.from + room) field.from = field.cursor - room;
    field.from = @min(field.from, field.length -| room);
    const from, const to = field.ends();
    const columnOf = struct {
        fn of(self: *const ValueField, face: Canvas.Font, area: Box, place: usize) i32 {
            return area.x + @as(i32, @intCast(place -| self.from)) * face.width;
        }
    }.of;
    if (from != to) {
        const left = columnOf(field, font, box, from);
        const right = @min(columnOf(field, font, box, to), box.right());
        canvas.fill(.{ .x = left, .y = box.y, .width = right - left, .height = box.height }, theme.selection);
    }
    canvas.text(font, box.x, box.y, box, color, field.text()[field.from..]);
    if (cursor_on) canvas.fill(.{ .x = columnOf(field, font, box, field.cursor), .y = box.y, .width = @max(2, @divTrunc(font.width, 6)), .height = box.height }, color);
}

test "value field: typing, selecting and taking away" {
    const testing = std.testing;
    var field: ValueField = .init("12.5");
    try testing.expectEqualStrings("12.5", field.selected());
    field.insert("-7\n");
    try testing.expectEqualStrings("-7", field.text());
    field.press(.home, false);
    field.press(.right, true);
    try testing.expectEqualStrings("-", field.selected());
    field.press(.delete, false);
    field.press(.end, false);
    field.insert("0");
    field.press(.left, false);
    field.press(.backspace, false);
    try testing.expectEqualStrings("0", field.text());
    var long: [200]u8 = @splat('9');
    field.insert(&long);
    try testing.expectEqual(most, field.text().len);
}
