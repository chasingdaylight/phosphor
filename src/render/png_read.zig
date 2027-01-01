//! Reads the PNG files that `png.zig` writes, and others of the same kind:
//! 8 bits per part, with or without alpha, not interlaced.
const std = @import("std");
const png_constants = @import("../constants/png.zig");

pub const Error = error{ OutOfMemory, NotPng, Damaged, UnsupportedKind };

/// Red, green, and blue of each pixel, row by row from the top.
pub const Picture = struct {
    width: u32,
    height: u32,
    rgb: []u8,

    pub fn deinit(picture: Picture, gpa: std.mem.Allocator) void {
        gpa.free(picture.rgb);
    }
};

pub fn decode(gpa: std.mem.Allocator, bytes: []const u8) Error!Picture {
    if (!std.mem.startsWith(u8, bytes, png_constants.signature)) return error.NotPng;
    var packed_data: std.ArrayList(u8) = .empty;
    defer packed_data.deinit(gpa);
    var width: u32 = 0;
    var height: u32 = 0;
    var parts: usize = 0;
    var at: usize = png_constants.signature.len;
    while (at + 12 <= bytes.len) {
        const length = std.mem.readInt(u32, bytes[at..][0..4], .big);
        const kind = bytes[at + 4 ..][0..4];
        if (length > bytes.len - at - 12) return error.Damaged;
        const data = bytes[at + 8 ..][0..length];
        at += 12 + length;
        if (std.mem.eql(u8, kind, "IHDR")) {
            if (length != 13) return error.Damaged;
            width = std.mem.readInt(u32, data[0..4], .big);
            height = std.mem.readInt(u32, data[4..8], .big);
            parts = switch (data[9]) {
                png_constants.rgb => 3,
                png_constants.rgb_alpha => 4,
                else => return error.UnsupportedKind,
            };
            // The last is the interlace method.
            if (data[8] != png_constants.bits or data[12] != 0) return error.UnsupportedKind;
        } else if (std.mem.eql(u8, kind, "IDAT")) {
            try packed_data.appendSlice(gpa, data);
        } else if (std.mem.eql(u8, kind, "IEND")) break;
    }
    if (width == 0 or height == 0 or parts == 0) return error.Damaged;
    const stride = parts * @as(usize, width);
    var in: std.Io.Reader = .fixed(packed_data.items);
    var window: [std.compress.flate.max_window_len]u8 = undefined;
    var stream: std.compress.flate.Decompress = .init(&in, .zlib, &window);
    const lines = stream.reader.allocRemaining(gpa, .limited((stride + 1) * height + 1)) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.ReadFailed, error.StreamTooLong => return error.Damaged,
    };
    defer gpa.free(lines);
    if (lines.len != (stride + 1) * height) return error.Damaged;
    const rgb = try gpa.alloc(u8, 3 * @as(usize, width) * height);
    errdefer gpa.free(rgb);
    for (0..height) |y| {
        const line = lines[y * (stride + 1) ..][0 .. stride + 1];
        const above: ?[]const u8 = if (y > 0) lines[(y - 1) * (stride + 1) + 1 ..][0..stride] else null;
        try unfilter(line[0], line[1..], above, parts);
        for (0..width) |x| rgb[3 * (y * width + x) ..][0..3].* = line[1 + x * parts ..][0..3].*;
    }
    return .{ .width = width, .height = height, .rgb = rgb };
}

/// Undoes the filter of a row in place; `above` is the row before it,
/// already undone.
fn unfilter(filter: u8, row: []u8, above: ?[]const u8, parts: usize) error{Damaged}!void {
    if (filter > 4) return error.Damaged;
    for (row, 0..) |*byte, i| {
        const left: u8 = if (i >= parts) row[i - parts] else 0;
        const up: u8 = if (above) |it| it[i] else 0;
        const corner: u8 = if (i >= parts) if (above) |it| it[i - parts] else 0 else 0;
        byte.* +%= switch (filter) {
            0 => 0,
            1 => left,
            2 => up,
            3 => @intCast((@as(u16, left) + up) / 2),
            else => paethPredictor(left, up, corner),
        };
    }
}

/// The Paeth predictor: of the three neighbors, the one nearest to
/// left + up - corner.
fn paethPredictor(left: u8, up: u8, corner: u8) u8 {
    const guess = @as(i16, left) + up - corner;
    const from_left = @abs(guess - left);
    const from_up = @abs(guess - up);
    const from_corner = @abs(guess - corner);
    if (from_left <= from_up and from_left <= from_corner) return left;
    return if (from_up <= from_corner) up else corner;
}
