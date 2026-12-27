//! The audience view: the theater with the picture on its dome.
const std = @import("std");
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");
const Buffer = @import("Buffer.zig");
const Texture = @import("Texture.zig");
const Pipelines = @import("Pipelines.zig");
const pass = @import("pass.zig");
const shared = @import("shared.zig");
const Lids = @import("cover.zig").Lids;
const Theater = @import("../theater/Theater.zig");

const Scene = @This();

/// Pixels drawn per pixel shown, across; smooths the edges of the seats.
const detail = 1.5;

picture: Texture = .{},
depth: Texture = .{},
blocks: Buffer = .{ .use = .vertices },
count: u32 = 0,

pub fn deinit(scene: *Scene, gpu: *Gpu) void {
    scene.picture.deinit(gpu);
    scene.depth.deinit(gpu);
    scene.blocks.deinit(gpu);
}

/// Fits the picture to the size it is shown at. The GPU must be idle.
pub fn resize(scene: *Scene, gpu: *Gpu, width: u32, height: u32) Gpu.Error!void {
    const wide: u32 = @intFromFloat(@as(f64, @floatFromInt(@max(width, 1))) * detail);
    const high: u32 = @intFromFloat(@as(f64, @floatFromInt(@max(height, 1))) * detail);
    if (scene.picture.width == wide and scene.picture.height == high) return;
    scene.picture.deinit(gpu);
    scene.depth.deinit(gpu);
    scene.picture = try .init(gpu, .{ .width = wide, .height = high });
    scene.depth = try .init(gpu, .{ .width = wide, .height = high, .format = Texture.depth_format });
}

fn four(v: Theater.Vec, w: f64) [4]f32 {
    return .{ @floatCast(v[0]), @floatCast(v[1]), @floatCast(v[2]), @floatCast(w) };
}

/// Records the drawing. `dome` must be readable with its reduced copies, and
/// the GPU must be done with the last frame.
pub fn draw(scene: *Scene, gpu: *Gpu, pipelines: *const Pipelines, theater: *Theater, dome: *const Texture, lids: Lids) Gpu.Error!void {
    if (theater.rebuilt or scene.blocks.handle == .none) {
        const blocks = theater.blocks.items;
        try scene.blocks.reserve(gpu, blocks.len * @sizeOf(shared.Block));
        @memcpy(scene.blocks.items(shared.Block)[0..blocks.len], blocks);
        scene.count = @intCast(blocks.len);
        theater.rebuilt = false;
    }
    const settings = theater.settings;
    const axes = theater.axes();
    const aspect = @as(f64, @floatFromInt(scene.picture.width)) / @as(f64, @floatFromInt(scene.picture.height));
    const tilt = std.math.degreesToRadians(settings.tilt);
    const push: shared.TheaterPush = .{
        .eye = four(theater.eye, @tan(std.math.degreesToRadians(theater.view / 2))),
        .right = four(axes.right, aspect),
        .up = four(axes.up, 0),
        .ahead = four(axes.ahead, 0),
        .dome = four(.{ settings.radius(), settings.rim, @sin(tilt) }, @cos(tilt)),
        .more = four(.{ std.math.degreesToRadians(settings.field / 2), settings.light / 100, settings.slope() }, @floatFromInt(dome.levels - 1)),
        .lids = lids,
    };
    scene.picture.drawable(gpu);
    scene.depth.drawable(gpu);
    pass.begin(gpu, .{ .view = scene.picture.target, .width = scene.picture.width, .height = scene.picture.height, .depth = scene.depth.target });
    pipelines.use(gpu, pipelines.theater, &push, dome);
    gpu.d.vkCmdDraw(gpu.commands, 3, 1, 0, 0);
    pipelines.use(gpu, pipelines.block, &push, dome);
    gpu.d.vkCmdBindVertexBuffers(gpu.commands, 0, 1, &.{scene.blocks.handle}, &.{0});
    gpu.d.vkCmdDraw(gpu.commands, 36, scene.count, 0, 0);
    pass.end(gpu);
    scene.picture.readable(gpu);
}
