//! The font of the labels on the pictures of the documentation. The
//! letters are written as outlines, so that a label looks the same
//! wherever the picture is shown and stays sharp at any size.
const std = @import("std");
const w = @import("win32").everything;
const Canvas = @import("../Canvas.zig");
const font_files = @import("../win32/fonts.zig");
const look = @import("../../constants/doc_pictures.zig").label;

const LabelFont = @This();

/// The outlines are read this many times larger, since the system gives
/// them in whole pixels of that size.
const measure = look.font_measure;

large: ?w.HFONT,
/// Only measures.
ruler: Canvas,
/// Of a line, in pixels of the picture.
height: i32,
/// From the top of a line down to the line that the letters stand on.
ascent: f32,

pub fn init() Canvas.Error!LabelFont {
    font_files.load();
    var ruler: Canvas = try .init(1, 1);
    errdefer ruler.deinit();
    const large = w.CreateFontA(-look.font_size * measure, 0, 0, 0, @intCast(@backingInt(w.FW_BOLD)), 0, 0, 0, 0, 0, 0, @backingInt(w.ANTIALIASED_QUALITY), @backingInt(w.VARIABLE_PITCH), font_files.sans) orelse return error.WindowSystem;
    errdefer _ = w.DeleteObject(large);
    const earlier = w.SelectObject(ruler.context, large);
    defer _ = w.SelectObject(ruler.context, earlier);
    var metrics: w.TEXTMETRICA = undefined;
    if (w.GetTextMetricsA(ruler.context, &metrics) == 0) return error.WindowSystem;
    return .{
        .large = large,
        .ruler = ruler,
        .height = @divTrunc(metrics.tmAscent + metrics.tmDescent + measure - 1, measure),
        .ascent = shrunk(metrics.tmAscent),
    };
}

pub fn deinit(font: *LabelFont) void {
    _ = w.DeleteObject(font.large);
    font.ruler.deinit();
}

fn shrunk(large: i32) f32 {
    return @as(f32, @floatFromInt(large)) / measure;
}

/// Pixels that these words take in a line.
pub fn widthOf(font: *const LabelFont, words: []const u8) i32 {
    return @intFromFloat(@ceil(font.before(words, words.len)));
}

/// Where the letter at `count` begins, in pixels from the first.
fn before(font: *const LabelFont, words: []const u8, count: usize) f32 {
    if (count == 0) return 0;
    const earlier = w.SelectObject(font.ruler.context, font.large);
    defer _ = w.SelectObject(font.ruler.context, earlier);
    var size: w.SIZE = std.mem.zeroes(w.SIZE);
    _ = w.GetTextExtentPoint32A(font.ruler.context, @ptrCast(words.ptr), @intCast(count), &size);
    return shrunk(size.cx);
}

const one: w.FIXED = .{ .fract = 0, .value = 1 };
const none: w.FIXED = .{ .fract = 0, .value = 0 };
const upright: w.MAT2 = .{ .eM11 = one, .eM12 = none, .eM21 = none, .eM22 = one };

/// A place in an outline as the system gives it: two numbers of 16 bits
/// before and 16 after the point, across and up.
fn placeAt(bytes: []const u8) [2]f32 {
    var place: [2]f32 = undefined;
    for (&place, 0..) |*it, i| {
        const whole: f32 = @floatFromInt(std.mem.readInt(i16, bytes[4 * i + 2 ..][0..2], .little));
        const part: f32 = @floatFromInt(std.mem.readInt(u16, bytes[4 * i ..][0..2], .little));
        it.* = (whole + part / 65536) / measure;
    }
    return place;
}

/// Writes the outlines of one line of words as the `d` of an SVG path.
/// `x` and `top` are the upper left corner of the line. A letter that the
/// font cannot give is left out.
pub fn writePath(font: *const LabelFont, out: *std.Io.Writer, x: f32, top: f32, words: []const u8) std.Io.Writer.Error!void {
    const earlier = w.SelectObject(font.ruler.context, font.large);
    defer _ = w.SelectObject(font.ruler.context, earlier);
    const line = top + font.ascent;
    var buffer: [16 * 1024]u8 = undefined;
    for (words, 0..) |letter, i| {
        var metrics: w.GLYPHMETRICS = undefined;
        const length = w.GetGlyphOutlineW(font.ruler.context, letter, w.GGO_NATIVE, &metrics, buffer.len, &buffer, &upright);
        if (length == 0 or length > buffer.len) continue;
        const left = x + font.before(words, i);
        var rest: []const u8 = buffer[0..length];
        // Each closed curve: its length, its kind, its first place, and
        // then runs of places that are lines or curves.
        while (rest.len >= 16) {
            const size = @min(std.mem.readInt(u32, rest[0..4], .little), rest.len);
            if (size < 16) break;
            const start = placeAt(rest[8..16]);
            try out.print("M{d:.2} {d:.2}", .{ left + start[0], line - start[1] });
            var runs = rest[16..size];
            rest = rest[size..];
            while (runs.len >= 4) {
                const kind = std.mem.readInt(u16, runs[0..2], .little);
                const count = std.mem.readInt(u16, runs[2..4], .little);
                if (runs.len < 4 + 8 * @as(usize, count)) break;
                const places = runs[4..][0 .. 8 * @as(usize, count)];
                runs = runs[4 + places.len ..];
                try writeRun(out, kind, places, left, line);
            }
            try out.writeByte('Z');
        }
    }
}

fn writeRun(out: *std.Io.Writer, kind: u32, places: []const u8, left: f32, line: f32) std.Io.Writer.Error!void {
    const count = places.len / 8;
    switch (kind) {
        w.TT_PRIM_LINE => for (0..count) |i| {
            const to = placeAt(places[8 * i ..][0..8]);
            try out.print("L{d:.2} {d:.2}", .{ left + to[0], line - to[1] });
        },
        // Every place but the last bends the curve; between two of them,
        // the curve passes through the middle.
        w.TT_PRIM_QSPLINE => for (0..count -| 1) |i| {
            const bend = placeAt(places[8 * i ..][0..8]);
            const next = placeAt(places[8 * (i + 1) ..][0..8]);
            const to: [2]f32 = if (i + 2 == count) next else .{ (bend[0] + next[0]) / 2, (bend[1] + next[1]) / 2 };
            try out.print("Q{d:.2} {d:.2} {d:.2} {d:.2}", .{ left + bend[0], line - bend[1], left + to[0], line - to[1] });
        },
        w.TT_PRIM_CSPLINE => for (0..count / 3) |i| {
            try out.writeByte('C');
            for (0..3) |part| {
                const at = placeAt(places[8 * (3 * i + part) ..][0..8]);
                try out.print("{s}{d:.2} {d:.2}", .{ if (part == 0) "" else " ", left + at[0], line - at[1] });
            }
        },
        else => {},
    }
}
