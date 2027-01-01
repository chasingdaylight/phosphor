//! Reads the PNG files that `png.zig` writes, and others of the same kind:
//! 8 bits per part, with or without alpha, not interlaced. The PNG reader
//! of rstd does the work.
const std = @import("std");
const rstd = @import("rstd");

const codec = rstd.rgl.codecs.png;

pub const Error = codec.DecodeError;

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
    var image = try codec.decode(gpa, bytes, .{});
    defer image.deinit(gpa);
    const rgb = try gpa.alloc(u8, 3 * image.data.len);
    for (image.data, 0..) |pixel, i| rgb[3 * i ..][0..3].* = .{ pixel.r, pixel.g, pixel.b };
    return .{ .width = image.width, .height = image.height, .rgb = rgb };
}
