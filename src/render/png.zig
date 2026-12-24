//! Writes an energy image as an 8-bit RGB PNG.
const std = @import("std");
const Image = @import("Image.zig");

pub const Look = struct {
    /// Linear color of a saturated phosphor.
    color: [3]f32 = .{ 0.55, 1.0, 0.35 },
    exposure: f32 = 1.0,
    gamma: f32 = 2.2,
};

fn chunk(out: *std.Io.Writer, kind: *const [4]u8, data: []const u8) std.Io.Writer.Error!void {
    try out.writeInt(u32, @intCast(data.len), .big);
    try out.writeAll(kind);
    try out.writeAll(data);
    var crc: std.hash.Crc32 = .init();
    crc.update(kind);
    crc.update(data);
    try out.writeInt(u32, crc.final(), .big);
}

/// Writes the image to `out`. Energy maps to light as 1 - exp(-e).
pub fn write(gpa: std.mem.Allocator, out: *std.Io.Writer, image: *Image, look: Look) (std.Io.Writer.Error || error{OutOfMemory})!void {
    try out.writeAll("\x89PNG\r\n\x1a\n");
    var header: [13]u8 = undefined;
    std.mem.writeInt(u32, header[0..4], image.size, .big);
    std.mem.writeInt(u32, header[4..8], image.size, .big);
    header[8..13].* = .{ 8, 2, 0, 0, 0 };
    try chunk(out, "IHDR", &header);

    var packed_data: std.Io.Writer.Allocating = .init(gpa);
    defer packed_data.deinit();
    try packed_data.ensureUnusedCapacity(64);
    const window = try gpa.alloc(u8, 2 * std.compress.flate.max_window_len);
    defer gpa.free(window);
    var deflate: std.compress.flate.Compress = try .init(&packed_data.writer, window, .zlib, .level_4);
    const line = try gpa.alloc(u8, 1 + 3 * @as(usize, image.size));
    defer gpa.free(line);
    line[0] = 0;
    for (0..image.size) |y| {
        for (image.row(@intCast(y)), 0..) |energy, x| {
            const light = 1 - @exp(-look.exposure * energy);
            for (look.color, 0..) |part, c| {
                const value = std.math.pow(f32, std.math.clamp(light * part, 0, 1), 1 / look.gamma);
                line[1 + 3 * x + c] = @intFromFloat(@round(value * 255));
            }
        }
        try deflate.writer.writeAll(line);
    }
    try deflate.finish();
    try chunk(out, "IDAT", packed_data.written());
    try chunk(out, "IEND", "");
}
