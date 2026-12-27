//! The strokes of a text for `definition characters`, in either font. The
//! Digistar font is unknown, but its size and anchor are known: a line starts
//! at the origin and runs along +x with +z up, one meter per character, which
//! centers a digit in a sign made for it.
const std = @import("std");
const font = @import("../constants/font.zig");
const physical = @import("../constants/physical.zig");
const letters = @import("../objects/letters.zig");
const Model = @import("../model/Model.zig");

pub const Font = enum {
    /// The font of the grids, `../data/letters.txt`; also has small letters.
    hershey,
    /// Our own, `../constants/font.zig`: single strokes, capitals only.
    plain,
};

fn strokesOf(char: u8) ?[]const u8 {
    const upper = std.ascii.toUpper(char);
    for (font.glyphs) |glyph| {
        if (glyph[0] == upper) return glyph[1];
    }
    return null;
}

/// The points of a text in the plain font, stroke by stroke. `x` grows by 1
/// per character; `z` is the height.
const Strokes = struct {
    text: []const u8,
    column: usize = 0,
    /// The remaining strokes of the character.
    rest: []const u8 = "",
    entered: bool = false,

    /// Characters missing from the font are blank.
    fn next(strokes: *Strokes) ?Point {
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
pub fn model(arena: std.mem.Allocator, font_used: Font, text: []const u8) error{OutOfMemory}!Model {
    var records: std.ArrayList(Model.Record) = .empty;
    switch (font_used) {
        .plain => {
            var strokes: Strokes = .{ .text = text };
            while (strokes.next()) |it| try records.append(arena, recordOf(it));
        },
        .hershey => for (text, 0..) |char, column| {
            // The same height as the plain font.
            const unit = 6 * font.row_height / @as(f64, letters.height);
            const middle = @as(f64, @floatFromInt(column)) + 0.5;
            var points = letters.pointsOf(char);
            while (points.next()) |it| try records.append(arena, recordOf(.{ .x = middle + unit * it.x, .z = unit * it.y, .begins = it.begins }));
        },
    }
    var result: Model = .init(arena);
    result.records = records.items;
    return result;
}

const Point = struct { x: f64, z: f64, begins: bool };

fn recordOf(it: Point) Model.Record {
    return .{
        .kind = if (it.begins) .move else .draw,
        .point = .{ .pos = .{ it.x / physical.light_year, 0, it.z / physical.light_year }, .brightness = 1 },
    };
}

test "glyphs: a digit is in the middle of its place and as high in both fonts" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    for (std.enums.values(Font)) |which| {
        var least = [2]f64{ 9, 9 };
        var most = [2]f64{ -9, -9 };
        const made = try model(arena.allocator(), which, " 8");
        try std.testing.expect(made.records[0].kind == .move);
        for (made.records) |record| for ([_]usize{ 0, 2 }, &least, &most) |axis, *low, *high| {
            const at = record.point.pos[axis] * physical.light_year;
            low.* = @min(low.*, at);
            high.* = @max(high.*, at);
        };
        try std.testing.expectApproxEqAbs(1.5, (least[0] + most[0]) / 2, 1e-6);
        try std.testing.expectApproxEqAbs(0, least[1], 1e-6);
        try std.testing.expectApproxEqAbs(0.92, most[1], 1e-6);
    }
    // Only one of the fonts has small letters.
    try std.testing.expectEqual((try model(arena.allocator(), .plain, "A")).records.len, (try model(arena.allocator(), .plain, "a")).records.len);
    try std.testing.expect((try model(arena.allocator(), .hershey, "A")).records.len != (try model(arena.allocator(), .hershey, "a")).records.len);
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
