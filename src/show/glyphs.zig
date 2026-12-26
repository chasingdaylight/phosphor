//! A plain stroke font for `definition characters`. The original's
//! font is not known; this one is our own. Size and anchor are: a
//! line starts at the origin and runs along +x with +z up, one meter
//! per character, which centers a digit in a sign made for it.
const std = @import("std");
const Model = @import("../model/Model.zig");

const Glyph = struct { u8, []const u8 };

/// Strokes as grid points, column 0 to 4 then row 0 to 6, the
/// strokes of a glyph separated by spaces.
const glyphs = [_]Glyph{
    .{ 'A', "00042644 4440 0343" },
    .{ 'B', "0006364534330333 334241300000" },
    .{ 'C', "4536160501103041" },
    .{ 'D', "00062644422000" },
    .{ 'E', "46060040 0333" },
    .{ 'F', "460600 0333" },
    .{ 'G', "45361605011030414323" },
    .{ 'H', "0006 4640 0343" },
    .{ 'I', "1636 2620 1030" },
    .{ 'J', "4641301001" },
    .{ 'K', "0006 4602 1340" },
    .{ 'L', "060040" },
    .{ 'M', "0006234640" },
    .{ 'N', "00064046" },
    .{ 'O', "163645413010010516" },
    .{ 'P', "00063645443303" },
    .{ 'Q', "163645413010010516 2240" },
    .{ 'R', "00063645443303 2340" },
    .{ 'S', "45361605041333424130100100" },
    .{ 'T', "0646 2620" },
    .{ 'U', "060110304146" },
    .{ 'V', "062046" },
    .{ 'W', "0610233046" },
    .{ 'X', "0046 0640" },
    .{ 'Y', "062346 2320" },
    .{ 'Z', "06460040" },
    .{ '0', "163645413010010516 1135" },
    .{ '1', "152620 1030" },
    .{ '2', "05163645440040" },
    .{ '3', "0516364544334241301001 1333" },
    .{ '4', "3036020242" },
    .{ '5', "4606033342413000" },
    .{ '6', "3616050110304142330302" },
    .{ '7', "06462320" },
    .{ '8', "130405163645443313020110304142 4233" },
    .{ '9', "1030414536160504134344" },
    .{ '.', "2021" },
    .{ ',', "2110" },
    .{ ':', "2122 2425" },
    .{ ';', "2110 2425" },
    .{ '!', "2622 2021" },
    .{ '?', "051636454422 2021" },
    .{ '-', "1333" },
    .{ '_', "0040" },
    .{ '+', "1333 2224" },
    .{ '=', "0242 0444" },
    .{ '/', "0046" },
    .{ '"', "1614 3634" },
    .{ '`', "1624" },
    .{ '(', "36251130" },
    .{ ')', "16253110" },
    .{ '*', "2125 0244 0442" },
    .{ '#', "1016 3036 0242 0444" },
    .{ '&', "40050616241402011030" },
    .{ '%', "0046 0605 4140" },
};

const cell = 0.7 / 4.0;
const inset = 0.15;
const row_height = 0.92 / 6.0;

fn strokesOf(char: u8) ?[]const u8 {
    const upper = std.ascii.toUpper(char);
    for (glyphs) |glyph| {
        if (glyph[0] == upper) return glyph[1];
    }
    return null;
}

/// The text as a line model, allocated in `arena`; characters the
/// font lacks are blank.
pub fn model(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Model {
    var records: std.ArrayList(Model.Record) = .empty;
    for (text, 0..) |char, column| {
        var strokes = std.mem.tokenizeScalar(u8, strokesOf(char) orelse continue, ' ');
        const left = @as(f64, @floatFromInt(column)) + inset;
        while (strokes.next()) |stroke| {
            var i: usize = 0;
            while (i + 1 < stroke.len) : (i += 2) {
                const x = left + cell * @as(f64, @floatFromInt(stroke[i] - '0'));
                const z = row_height * @as(f64, @floatFromInt(stroke[i + 1] - '0'));
                try records.append(arena, .{
                    .kind = if (i == 0) .move else .draw,
                    .point = .{ .pos = .{ x / Model.light_year, 0, z / Model.light_year }, .brightness = 1 },
                });
            }
        }
    }
    var result: Model = .init(arena);
    result.records = records.items;
    return result;
}

test "glyphs: every stroke is whole points on the grid" {
    for (glyphs) |glyph| {
        var strokes = std.mem.tokenizeScalar(u8, glyph[1], ' ');
        while (strokes.next()) |stroke| {
            try std.testing.expect(stroke.len % 2 == 0 and stroke.len >= 4);
            for (stroke, 0..) |c, i| try std.testing.expect(c >= '0' and c <= if (i % 2 == 0) @as(u8, '4') else '6');
        }
    }
}
