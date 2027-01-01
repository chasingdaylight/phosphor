//! The picture on the round monitor in the theater. The monitor of a Digistar
//! II has a white phosphor and no defocus, and the lens cover does not matter
//! to it, so it needs a picture of its own.
const std = @import("std");
const preview_constants = @import("../constants/console.zig").preview;
const Dome = @import("../gpu/Dome.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Pipelines = @import("../gpu/Pipelines.zig");
const Raster = @import("../render/Raster.zig");
const Beam = @import("../render/beam.zig").Beam;
const Painter = @import("../show/paint.zig").Painter;
const Stage = @import("../show/Stage.zig");

const Preview = @This();

const color = @as(@Vector(3, f32), preview_constants.white) * @as(@Vector(3, f32), @splat(preview_constants.brightness));

raster: Raster,
painter: Painter,
dome: Dome,
/// The show went on since the picture was drawn.
needs_redraw: bool = true,

pub fn init(gpa: std.mem.Allocator, io: std.Io, gpu: *Gpu) Gpu.Error!Preview {
    const raster: Raster = .collector(gpa, io, preview_constants.pixels);
    var painter: Painter = .init(gpa, preview_constants.pixels);
    // Sharp at every focus.
    painter.beams = @splat(Beam.init(preview_constants.pixels, 1));
    return .{ .raster = raster, .painter = painter, .dome = try .init(gpu, &raster, true) };
}

pub fn deinit(preview: *Preview, gpu: *Gpu) void {
    preview.dome.deinit(gpu);
    preview.raster.deinit();
    preview.painter.deinit();
}

/// Collects the marks, if the picture is stale.
pub fn paint(preview: *Preview, stage: *const Stage) error{OutOfMemory}!void {
    if (!preview.needs_redraw) return;
    preview.raster.clearMarks();
    try preview.painter.paint(&preview.raster, stage);
}

/// Draws what `paint` collected.
pub fn draw(preview: *Preview, gpu: *Gpu, pipelines: *const Pipelines) Gpu.Error!void {
    if (!preview.needs_redraw) return;
    try preview.dome.draw(gpu, pipelines, &preview.raster, .{ .color = color, .exposure = preview_constants.exposure }, .round, .open);
    preview.needs_redraw = false;
}
