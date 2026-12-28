//! The letters of `../data/letters.txt`, which label the grids in the same
//! font as on a Digistar. Show text also uses it, unless the plain font of
//! `../constants/font.zig` is chosen.
const std = @import("std");

/// Of a capital, in units of the points.
pub const height = 21;

/// Between two strokes of a letter.
const pen_up = "/";

pub const Point = struct { x: f64, y: f64, begins: bool };

/// The points of a letter, stroke by stroke. `x` is from its middle, `y` from
/// its foot.
pub const PointReader = struct {
    words: std.mem.TokenIterator(u8, .scalar),
    begins: bool = true,

    pub fn next(points: *PointReader) ?Point {
        while (points.words.next()) |word| {
            if (std.mem.eql(u8, word, pen_up)) {
                points.begins = true;
                continue;
            }
            const x, const y = std.mem.cutScalar(u8, word, ',') orelse return null;
            defer points.begins = false;
            return .{ .x = number(x) orelse return null, .y = number(y) orelse return null, .begins = points.begins };
        }
        return null;
    }
};

fn number(word: []const u8) ?f64 {
    return @floatFromInt(std.fmt.parseInt(i32, word, 10) catch return null);
}

/// None for a space or a character missing in the font.
pub fn pointsOf(char: u8) PointReader {
    var lines = std.mem.tokenizeAny(u8, @embedFile("../data/letters.txt"), "\r\n");
    while (lines.next()) |line| {
        const code, const strokes = std.mem.cutScalar(u8, line, ' ') orelse continue;
        if (std.fmt.parseInt(u8, code, 10) catch continue == char) return .{ .words = std.mem.tokenizeScalar(u8, strokes, ' ') };
    }
    return .{ .words = std.mem.tokenizeScalar(u8, "", ' ') };
}
