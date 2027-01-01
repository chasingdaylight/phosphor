//! Writes 8-bit RGB PNG files.
const std = @import("std");
const png_constants = @import("../constants/png.zig");
const Image = @import("Image.zig");
const tone = @import("tone.zig");

fn chunk(out: *std.Io.Writer, kind: *const [4]u8, data: []const u8) std.Io.Writer.Error!void {
    try out.writeInt(u32, @intCast(data.len), .big);
    try out.writeAll(kind);
    try out.writeAll(data);
    var crc: std.hash.Crc32 = .init();
    crc.update(kind);
    crc.update(data);
    try out.writeInt(u32, crc.final(), .big);
}

const Error = std.Io.Writer.Error || error{OutOfMemory};

/// Writes a picture whose rows come from `source.row(y, rgb)`.
pub fn encode(gpa: std.mem.Allocator, out: *std.Io.Writer, width: u32, height: u32, source: anytype) Error!void {
    try out.writeAll(png_constants.signature);
    var header: [13]u8 = undefined;
    std.mem.writeInt(u32, header[0..4], width, .big);
    std.mem.writeInt(u32, header[4..8], height, .big);
    header[8..13].* = .{ png_constants.bits, png_constants.rgb, 0, 0, 0 };
    try chunk(out, "IHDR", &header);

    var packed_data: std.Io.Writer.Allocating = .init(gpa);
    defer packed_data.deinit();
    try packed_data.ensureUnusedCapacity(64);
    const window = try gpa.alloc(u8, 2 * std.compress.flate.max_window_len);
    defer gpa.free(window);
    var deflate: std.compress.flate.Compress = try .init(&packed_data.writer, window, .zlib, .level_4);
    const line = try gpa.alloc(u8, 1 + 3 * @as(usize, width));
    defer gpa.free(line);
    line[0] = 0;
    for (0..height) |y| {
        source.row(@intCast(y), line[1..]);
        try deflate.writer.writeAll(line);
    }
    try deflate.finish();
    try chunk(out, "IDAT", packed_data.written());
    try chunk(out, "IEND", "");
}

const Toned = struct {
    image: *Image,
    table: tone.Table,

    fn row(toned: *const Toned, y: u32, rgb: []u8) void {
        for (toned.image.row(y), 0..) |energy, x| rgb[3 * x ..][0..3].* = toned.table.of(energy);
    }
};

/// Writes the image to `out`.
pub fn write(gpa: std.mem.Allocator, out: *std.Io.Writer, image: *Image, look: tone.Look) Error!void {
    const toned: Toned = .{ .image = image, .table = .init(look) };
    try encode(gpa, out, image.size, image.size, &toned);
}
