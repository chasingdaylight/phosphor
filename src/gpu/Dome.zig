//! Draws the dome master on the GPU from the marks a `Raster` collected, as
//! `Raster.finish` and tone.zig do on the processor.
const std = @import("std");
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");
const Buffer = @import("Buffer.zig");
const Texture = @import("Texture.zig");
const Pipelines = @import("Pipelines.zig");
const pass = @import("pass.zig");
const shared = @import("shared.zig");
const Lids = @import("cover.zig").Lids;
const Raster = @import("../render/Raster.zig");
const tone = @import("../render/tone.zig");

const Dome = @This();

/// Beam energy, one texture per raster level.
energy: [Raster.max_levels]Texture = @splat(.{}),
/// The finished picture.
picture: Texture = .{},
marks: Buffer = .{ .use = .vertices },

/// `levels` keeps reduced copies of the picture, for showing it smaller.
pub fn init(gpu: *Gpu, raster: *const Raster, levels: bool) Gpu.Error!Dome {
    var dome: Dome = .{};
    errdefer dome.deinit(gpu);
    for (&dome.energy, 0..) |*texture, k| {
        const side = raster.sideOf(k);
        texture.* = try .init(gpu, .{ .width = side, .height = side, .format = gpu.energy_format });
    }
    dome.picture = try .init(gpu, .{ .width = raster.size, .height = raster.size, .levels = levels });
    return dome;
}

pub fn deinit(dome: *Dome, gpu: *Gpu) void {
    for (&dome.energy) |*texture| texture.deinit(gpu);
    dome.picture.deinit(gpu);
    dome.marks.deinit(gpu);
}

/// Records the drawing between `Gpu.begin` and `submit`, forgets the marks,
/// and leaves the picture readable by shaders.
pub fn draw(dome: *Dome, gpu: *Gpu, pipelines: *const Pipelines, raster: *Raster, look: tone.Look, shape: Raster.Shape, lids: Lids) Gpu.Error!void {
    var total: usize = 0;
    for (raster.levels) |level| total += level.marks.items.len;
    try dome.marks.reserve(gpu, total * @sizeOf(shared.Mark));
    const room = dome.marks.items(shared.Mark);
    gpu.d.vkCmdBindVertexBuffers(gpu.commands, 0, 1, &.{dome.marks.handle}, &.{0});
    var first: usize = 0;
    const top = raster.topLevel();
    var k = top + 1;
    while (k > 0) {
        k -= 1;
        const marks = raster.levels[k].marks.items;
        @memcpy(room[first..][0..marks.len], marks);
        const target = &dome.energy[k];
        target.drawable(gpu);
        pass.begin(gpu, .{ .view = target.target, .width = target.width, .height = target.height, .clear = k == top });
        if (k < top) {
            const wider = &dome.energy[k + 1];
            const step = 0.5 / @as(f32, @floatFromInt(wider.width));
            pipelines.use(gpu, pipelines.enlarge, &shared.EnlargePush{ .step = .{ step, step } }, wider);
            gpu.d.vkCmdDraw(gpu.commands, 3, 1, 0, 0);
        }
        if (marks.len > 0) {
            pipelines.use(gpu, pipelines.mark, &shared.MarkPush{ .side = @floatFromInt(target.width) }, null);
            gpu.d.vkCmdDraw(gpu.commands, 4, @intCast(marks.len), 0, @intCast(first));
        }
        pass.end(gpu);
        target.readable(gpu);
        first += marks.len;
    }
    raster.forget();

    dome.picture.drawable(gpu);
    pass.begin(gpu, .{ .view = dome.picture.target, .width = raster.size, .height = raster.size });
    pipelines.use(gpu, pipelines.tone, &shared.TonePush{
        .color = .{ look.color[0], look.color[1], look.color[2], look.exposure },
        .side = @floatFromInt(raster.size),
        .gamma = look.gamma,
        .round = if (shape == .round) 1 else 0,
        .lids = lids,
    }, &dome.energy[0]);
    gpu.d.vkCmdDraw(gpu.commands, 3, 1, 0, 0);
    pass.end(gpu);
    if (dome.picture.levels > 1) dome.picture.reduce(gpu) else dome.picture.readable(gpu);
}
