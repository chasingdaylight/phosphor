//! Writes 8-bit RGB PNG files, with the PNG writer of rstd.
const std = @import("std");
const rstd = @import("rstd");
const Image = @import("Image.zig");
const tone = @import("tone.zig");

const codec = rstd.rgl.codecs.png;

const Error = codec.EncodeRowsError;

/// Writes a picture whose rows come from `source.row(y, rgb)`.
pub fn encode(gpa: std.mem.Allocator, out: *std.Io.Writer, width: u32, height: u32, source: anytype) Error!void {
    return codec.encodeRows(gpa, out, width, height, .{ .color_type = .RGB, .level = .level_4 }, source);
}

const Toned = struct {
    image: *Image,
    table: tone.Table,

    pub fn row(toned: *const Toned, y: u32, rgb: []u8) void {
        for (toned.image.row(y), 0..) |energy, x| rgb[3 * x ..][0..3].* = toned.table.of(energy);
    }
};

/// Writes the image to `out`.
pub fn write(gpa: std.mem.Allocator, out: *std.Io.Writer, image: *Image, look: tone.Look) Error!void {
    const toned: Toned = .{ .image = image, .table = .init(look) };
    try encode(gpa, out, image.size, image.size, &toned);
}
