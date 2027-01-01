//! Draws the dome into the canvas on the CPU if there is no GPU.
const std = @import("std");
const lens_cover = @import("lens_cover");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Image = @import("../render/Image.zig");
const Raster = @import("../render/Raster.zig");
const Defocus = @import("../render/beam.zig").Defocus;
const tone = @import("../render/tone.zig");
const cover = @import("../gpu/cover.zig");
const Painter = @import("../show/paint.zig").Painter;
const Stage = @import("../show/Stage.zig");

const CpuRenderer = @This();

table: tone.Table,
/// That of the table.
look: tone.Look,
/// Fits the pane it was last drawn to.
buffers: ?struct { raster: Raster, image: Image, painter: Painter } = null,

pub fn deinit(fallback: *CpuRenderer, gpa: std.mem.Allocator) void {
    if (fallback.buffers) |*buffers| {
        buffers.image.deinit(gpa);
        buffers.raster.deinit();
        buffers.painter.deinit();
    }
    fallback.buffers = null;
}

pub fn init(look: tone.Look) CpuRenderer {
    return .{ .table = .init(look), .look = look };
}

pub fn setLook(fallback: *CpuRenderer, look: tone.Look) void {
    if (std.meta.eql(fallback.look, look)) return;
    fallback.look = look;
    fallback.table = .init(look);
}

/// The lids are glass within a `bezel`, and dark in the full screen.
pub fn draw(fallback: *CpuRenderer, gpa: std.mem.Allocator, io: std.Io, canvas: *Canvas, box: Box, stage: *const Stage, beam_width: f32, defocus: Defocus, bezel: ?u32, lids: cover.Lids) error{OutOfMemory}!void {
    const size: u32 = @intCast(box.width);
    if (fallback.buffers == null or fallback.buffers.?.image.size != size) {
        fallback.deinit(gpa);
        var raster: Raster = try .init(gpa, io, size);
        errdefer raster.deinit();
        fallback.buffers = .{ .raster = raster, .image = try .init(gpa, size), .painter = .init(gpa, size) };
    }
    const buffers = &fallback.buffers.?;
    buffers.painter.setBeam(beam_width, defocus);
    try buffers.painter.paint(&buffers.raster, stage);
    buffers.raster.finish(&buffers.image, .round);
    const shown_lids: cover.Lids = if (bezel == null) .open else lids;
    if (bezel == null) buffers.image.shade(lids);
    const left: u32 = @intCast(box.x);
    const top: u32 = @intCast(box.y);
    for (0..@min(size, canvas.height - top)) |y| {
        const from = buffers.image.row(@intCast(y));
        const to = canvas.row(@intCast(top + y))[left..];
        const width = @min(from.len, to.len);
        const radius = @as(f32, @floatFromInt(size)) / 2;
        const up = @as(f32, @floatFromInt(y)) + 0.5 - radius;
        const half_width = @sqrt(@max(radius * radius - up * up, 0));
        for (to[0..width], from[0..width], 0..) |*pixel, energy, x| {
            if (@abs(@as(f32, @floatFromInt(x)) + 0.5 - radius) > half_width) {
                pixel.* = bezel orelse 0;
                continue;
            }
            var rgb = fallback.table.of(energy);
            if (shown_lids.unshadowed == 0) {
                const covered = lens_cover.lid_opacity * (1 - cover.transmittance(shown_lids, (@as(f32, @floatFromInt(x)) + 0.5) / radius - 1, up / radius));
                for (&rgb) |*part| part.* = @intFromFloat(@as(f32, @floatFromInt(part.*)) * (1 - covered) + 255 * lens_cover.lid_gray * covered);
            }
            pixel.* = (@as(u32, rgb[0]) << 16) | (@as(u32, rgb[1]) << 8) | rgb[2];
        }
    }
}
