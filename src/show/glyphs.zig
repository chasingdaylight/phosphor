//! The strokes of a text for `definition characters`, in the font of
//! `../constants/font.zig`. Size and anchor are: a
//! line starts at the origin and runs along +x with +z up, one meter
//! per character, which centers a digit in a sign made for it.
const std = @import("std");
const font = @import("../constants/font.zig");
const physical = @import("../constants/physical.zig");
const Model = @import("../model/Model.zig");

fn strokesOf(char: u8) ?[]const u8 {
    const upper = std.ascii.toUpper(char);
    for (font.glyphs) |glyph| {
        if (glyph[0] == upper) return glyph[1];
    }
    return null;
}

/// The points of a text, stroke after stroke. `x` grows by 1 with each
/// character, `z` is the height.
pub const Strokes = struct {
    text: []const u8,
    column: usize = 0,
    /// What is left of the character's strokes.
    rest: []const u8 = "",
    entered: bool = false,

    pub const Point = struct { x: f64, z: f64, begins: bool };

    /// Characters the font lacks are blank.
    pub fn next(strokes: *Strokes) ?Point {
        while (strokes.rest.len == 0) {
            if (strokes.entered) strokes.column += 1;
            if (strokes.column >= strokes.text.len) return null;
            strokes.entered = true;
            strokes.rest = strokesOf(strokes.text[strokes.column]) orelse "";
        }
        const whole = strokesOf(strokes.text[strokes.column]).?;
        const at = whole.len - strokes.rest.len;
        const gap = strokes.rest[0] == ' ';
        const pair = strokes.rest[if (gap) 1 else 0..][0..2];
        strokes.rest = strokes.rest[if (gap) 3 else 2..];
        return .{
            .x = @as(f64, @floatFromInt(strokes.column)) + font.inset + font.cell * @as(f64, @floatFromInt(pair[0] - '0')),
            .z = font.row_height * @as(f64, @floatFromInt(pair[1] - '0')),
            .begins = at == 0 or gap,
        };
    }
};

/// The text as a line model, allocated in `arena`.
pub fn model(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Model {
    var records: std.ArrayList(Model.Record) = .empty;
    var strokes: Strokes = .{ .text = text };
    while (strokes.next()) |it| {
        try records.append(arena, .{
            .kind = if (it.begins) .move else .draw,
            .point = .{ .pos = .{ it.x / physical.light_year, 0, it.z / physical.light_year }, .brightness = 1 },
        });
    }
    var result: Model = .init(arena);
    result.records = records.items;
    return result;
}

test "glyphs: every stroke is whole points on the grid" {
    for (font.glyphs) |glyph| {
        var strokes = std.mem.tokenizeScalar(u8, glyph[1], ' ');
        while (strokes.next()) |stroke| {
            try std.testing.expect(stroke.len % 2 == 0 and stroke.len >= 4);
            for (stroke, 0..) |c, i| try std.testing.expect(c >= '0' and c <= if (i % 2 == 0) @as(u8, '4') else '6');
        }
    }
}
