//! The dome drawn by the processor into the canvas, where there is no
//! GPU to do it.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Image = @import("../render/Image.zig");
const Raster = @import("../render/Raster.zig");
const tone = @import("../render/tone.zig");
const Painter = @import("../show/paint.zig").Painter;
const Stage = @import("../show/Stage.zig");

const Fallback = @This();

table: tone.Table,
/// Fits the pane it was drawn to last.
made: ?struct { raster: Raster, image: Image, painter: Painter } = null,

pub fn deinit(fallback: *Fallback, gpa: std.mem.Allocator) void {
    if (fallback.made) |*made| {
        made.image.deinit(gpa);
        made.raster.deinit();
    }
    fallback.made = null;
}

pub fn draw(fallback: *Fallback, gpa: std.mem.Allocator, io: std.Io, canvas: *Canvas, box: Box, stage: *const Stage, beam_width: f32, bezel: u32) error{OutOfMemory}!void {
    const size: u32 = @intCast(box.width);
    if (fallback.made == null or fallback.made.?.image.size != size) {
        fallback.deinit(gpa);
        var raster: Raster = try .init(gpa, io, size);
        errdefer raster.deinit();
        fallback.made = .{ .raster = raster, .image = try .init(gpa, size), .painter = .init(size) };
    }
    const made = &fallback.made.?;
    made.painter.setWidth(beam_width);
    try made.painter.paint(&made.raster, stage);
    made.raster.finish(&made.image, .round);
    const left: u32 = @intCast(box.x);
    const top: u32 = @intCast(box.y);
    for (0..@min(size, canvas.height - top)) |y| {
        const from = made.image.row(@intCast(y));
        const to = canvas.row(@intCast(top + y))[left..];
        const width = @min(from.len, to.len);
        const radius = @as(f32, @floatFromInt(size)) / 2;
        const up = @as(f32, @floatFromInt(y)) + 0.5 - radius;
        const half = @sqrt(@max(radius * radius - up * up, 0));
        for (to[0..width], from[0..width], 0..) |*pixel, energy, x| {
            if (@abs(@as(f32, @floatFromInt(x)) + 0.5 - radius) > half) {
                pixel.* = bezel;
                continue;
            }
            const rgb = fallback.table.of(energy);
            pixel.* = (@as(u32, rgb[0]) << 16) | (@as(u32, rgb[1]) << 8) | rgb[2];
        }
    }
}
