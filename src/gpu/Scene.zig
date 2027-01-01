//! The theater view: the theater with the picture on its dome.
const std = @import("std");
const vk = @import("vulkan");
const Gpu = @import("Gpu.zig");
const Buffer = @import("Buffer.zig");
const Texture = @import("Texture.zig");
const Pipelines = @import("Pipelines.zig");
const pass = @import("pass.zig");
const shared = @import("shared.zig");
const Lids = @import("cover.zig").Lids;
const Theater = @import("../theater/Theater.zig");
const seating = @import("../theater/seating.zig");

const Scene = @This();

/// Pixels drawn per pixel shown, across; smooths the edges of the seats.
const supersampling = 1.5;

/// Lamps in the theater: whether the house lights are on, and shares of the full
/// light of the others.
pub const Lamps = struct { house: bool, cove: f32, strobe: f32 };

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
    const wide: u32 = @intFromFloat(@as(f64, @floatFromInt(@max(width, 1))) * supersampling);
    const high: u32 = @intFromFloat(@as(f64, @floatFromInt(@max(height, 1))) * supersampling);
    if (scene.picture.width == wide and scene.picture.height == high) return;
    scene.picture.deinit(gpu);
    scene.depth.deinit(gpu);
    scene.picture = try .init(gpu, .{ .width = wide, .height = high });
    scene.depth = try .init(gpu, .{ .width = wide, .height = high, .format = Texture.depth_format });
}

fn four(v: Theater.Vec, w: f64) [4]f32 {
    return .{ @floatCast(v[0]), @floatCast(v[1]), @floatCast(v[2]), @floatCast(w) };
}

/// Records the drawing. `dome` must be readable with its reduced copies, and so
/// must `preview`, the picture of the monitor, if the visitor sees it. The GPU
/// must be done with the last frame.
pub fn draw(scene: *Scene, gpu: *Gpu, pipelines: *const Pipelines, theater: *Theater, dome: *const Texture, preview: *const Texture, lettering: *const Texture, lids: Lids, lamps: Lamps) Gpu.Error!void {
    if (theater.blocks_changed or scene.blocks.handle == .null) {
        const blocks = theater.blocks.items;
        try scene.blocks.reserve(gpu, blocks.len * @sizeOf(shared.Block));
        @memcpy(scene.blocks.items(shared.Block)[0..blocks.len], blocks);
        scene.count = @intCast(blocks.len);
        theater.blocks_changed = false;
    }
    const settings = theater.settings;
    const axes = theater.axes();
    const aspect = @as(f64, @floatFromInt(scene.picture.width)) / @as(f64, @floatFromInt(scene.picture.height));
    const tilt = std.math.degreesToRadians(settings.tilt);
    const room = settings.roomLight(lamps.house);
    const cove = settings.coveLight(lamps.cove, lamps.house);
    const push: shared.TheaterPush = .{
        .eye = four(theater.eye, @tan(std.math.degreesToRadians(theater.view / 2))),
        .right = four(axes.right, aspect),
        .up = four(axes.up, cove[0]),
        .ahead = four(axes.ahead, cove[1]),
        .dome = four(.{ settings.radius(), settings.rim, @sin(tilt) }, @cos(tilt)),
        .params = four(.{ std.math.degreesToRadians(settings.field / 2), settings.light / 100, settings.slope() }, @floatFromInt(dome.levels - 1)),
        .lids = lids,
        .lamps = .{ room[0], room[1], lamps.strobe, cove[2] },
    };
    scene.picture.drawable(gpu);
    scene.depth.drawable(gpu);
    pass.begin(gpu, .{ .view = scene.picture.target, .width = scene.picture.width, .height = scene.picture.height, .depth = scene.depth.target });
    pipelines.bindLettering(gpu, lettering);
    pipelines.use(gpu, .theater, &push, dome);
    gpu.d.cmdDraw(gpu.commands, 3, 1, 0, 0);
    pipelines.use(gpu, .block, &push, dome);
    gpu.d.cmdBindVertexBuffers(gpu.commands, 0, &.{scene.blocks.handle}, &.{0});
    // See `seating.special_blocks`. The lens, the preview, and the mouse have clear parts, so they
    // are drawn after the rest.
    const plain = scene.count - seating.special_blocks.count;
    gpu.d.cmdDraw(gpu.commands, 36, plain, 0, 0);
    pipelines.use(gpu, .carpet, &push, dome);
    gpu.d.cmdDraw(gpu.commands, 36, seating.special_blocks.carpets, 0, plain + seating.special_blocks.carpet);
    pipelines.use(gpu, .projector_mark, &push, dome);
    gpu.d.cmdDraw(gpu.commands, 36, 1, 0, plain + seating.special_blocks.mark);
    if (theater.seesPreview()) {
        pipelines.use(gpu, .preview, &push, preview);
        gpu.d.cmdDraw(gpu.commands, 36, 1, 0, plain + seating.special_blocks.preview);
    }
    if (theater.hasDesk()) {
        pipelines.use(gpu, .mouse, &push, dome);
        gpu.d.cmdDraw(gpu.commands, 36, 1, 0, plain + seating.special_blocks.mouse);
    }
    pipelines.use(gpu, .lens, &push, dome);
    gpu.d.cmdDraw(gpu.commands, 36, 1, 0, plain + seating.special_blocks.lens);
    pass.end(gpu);
    scene.picture.readable(gpu);
}
