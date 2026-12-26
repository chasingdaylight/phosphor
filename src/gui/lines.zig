//! Lines of text that fill a box from its bottom up.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");

pub const Line = struct { color: Canvas.Color, text: []const u8 };

fn rowsOf(length: usize, columns: usize) usize {
    return @max(1, std.math.divCeil(usize, length, columns) catch 1);
}

/// Rows that `source`, with `len()` and `get(i) Line`, takes in all,
/// counted from its end up to `most`.
pub fn count(source: anytype, columns: usize, most: usize) usize {
    var rows: usize = 0;
    var i = source.len();
    while (i > 0 and rows < most) {
        i -= 1;
        rows += rowsOf(source.get(i).text.len, columns);
    }
    return @min(rows, most);
}

/// The last lines, wrapped, with the newest `skip` rows left out.
pub fn draw(canvas: *Canvas, font: Canvas.Font, box: Box, source: anytype, skip: usize) void {
    const columns: usize = @intCast(@max(1, @divTrunc(box.width, font.width)));
    const room: usize = @intCast(@max(0, @divTrunc(box.height, font.height)));
    var below: usize = 0;
    var i = source.len();
    while (i > 0 and below < skip + room) {
        i -= 1;
        const line: Line = source.get(i);
        var part = rowsOf(line.text.len, columns);
        while (part > 0) {
            part -= 1;
            defer below += 1;
            if (below < skip or below >= skip + room) continue;
            const y = box.bottom() - @as(i32, @intCast(below - skip + 1)) * font.height;
            const start = @min(part * columns, line.text.len);
            canvas.text(font, box.x, y, box, line.color, line.text[start..@min(start + columns, line.text.len)]);
        }
    }
}
