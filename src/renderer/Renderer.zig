//! Draws the pictures of the show on the GPU: the dome master and the
//! audience view. Of the operator window it knows only how large each is
//! there.
const std = @import("std");
const Box = @import("../gui/Box.zig");
const View = @import("../gui/View.zig");
const square = @import("../gui/layout.zig").square;
const Buffer = @import("../gpu/Buffer.zig");
const Dome = @import("../gpu/Dome.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Pipelines = @import("../gpu/Pipelines.zig");
const Scene = @import("../gpu/Scene.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const Texture = @import("../gpu/Texture.zig");
const pass = @import("../gpu/pass.zig");
const shared = @import("../gpu/shared.zig");
const Lids = @import("../gpu/cover.zig").Lids;
const vk = @import("../gpu/vk.zig");
const Raster = @import("../render/Raster.zig");
const Painter = @import("../show/paint.zig").Painter;
const Stage = @import("../show/Stage.zig");
const Theater = @import("../theater/Theater.zig");

const Renderer = @This();

/// What a frame is made of.
pub const Frame = struct {
    stage: *const Stage,
    view: *const View,
    theater: *Theater,
    /// The dome master differs from that of the last frame shown.
    stale: bool,

    fn lids(frame: *const Frame) Lids {
        return .at(frame.stage.cover.opening);
    }
};

/// A surface that a picture is shown on.
pub const Target = struct { picture: View.Picture, chain: *Swapchain, width: u32, height: u32 };

gpu: Gpu,
pipelines: Pipelines,
raster: Raster,
painter: Painter,
dome: Dome,
scene: Scene = .{},

/// `size` is that of the dome master, whatever size it is shown at.
pub fn init(gpa: std.mem.Allocator, io: std.Io, size: u32, for_window: bool) Gpu.Error!Renderer {
    var gpu: Gpu = try .init(for_window);
    errdefer gpu.deinit();
    var pipelines: Pipelines = try .init(&gpu);
    errdefer pipelines.deinit(&gpu);
    const raster: Raster = .collector(gpa, io, size);
    return .{ .gpu = gpu, .pipelines = pipelines, .raster = raster, .painter = .init(size), .dome = try .init(&gpu, &raster, true) };
}

pub fn deinit(renderer: *Renderer) void {
    const gpu = &renderer.gpu;
    _ = gpu.d.vkDeviceWaitIdle(gpu.device);
    renderer.scene.deinit(gpu);
    renderer.dome.deinit(gpu);
    renderer.raster.deinit();
    renderer.pipelines.deinit(gpu);
    gpu.deinit();
}

/// The work of the processor, the marks on the dome, while the GPU may still
/// be busy with the last frame.
fn prepare(renderer: *Renderer, frame: *const Frame) error{OutOfMemory}!void {
    if (!frame.stale) return;
    renderer.painter.setBeam(frame.view.beam_width, frame.view.defocus);
    try renderer.painter.paint(&renderer.raster, frame.stage);
}

/// Shows a frame on the surfaces that accept one now. False if none does;
/// then the frame is still `stale`.
pub fn show(renderer: *Renderer, frame: *const Frame, targets: []const Target) Gpu.Error!bool {
    const gpu = &renderer.gpu;
    try renderer.prepare(frame);
    try gpu.wait();
    const Ready = struct { target: Target, index: u32 };
    var ready: [Gpu.most_semaphores]Ready = undefined;
    var free: [Gpu.most_semaphores]vk.Semaphore = undefined;
    var drawn: [Gpu.most_semaphores]vk.Semaphore = undefined;
    var count: usize = 0;
    for (targets) |target| {
        const index = try target.chain.next(gpu, target.width, target.height) orelse continue;
        ready[count] = .{ .target = target, .index = index };
        free[count] = target.chain.free;
        drawn[count] = target.chain.drawn[index];
        count += 1;
    }
    if (count == 0) {
        // The marks must be prepared again.
        renderer.raster.forget();
        return false;
    }
    _ = try gpu.begin();
    try renderer.drawDome(frame);
    const color = vk.VK_IMAGE_ASPECT_COLOR_BIT;
    const drawing = vk.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
    for (ready[0..count]) |it| {
        const target = it.target;
        const image = target.chain.images[it.index];
        Texture.barrier(gpu, image, color, 0, 1, vk.VK_IMAGE_LAYOUT_UNDEFINED, drawing);
        try renderer.draw(frame, target.picture, target.chain.views[it.index], target.width, target.height);
        Texture.barrier(gpu, image, color, 0, 1, drawing, vk.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR);
    }
    try gpu.submit(free[0..count], drawn[0..count]);
    for (ready[0..count]) |it| try it.target.chain.show(gpu, it.index);
    return true;
}

/// Draws a picture into `back` instead, four bytes per pixel.
pub fn shoot(renderer: *Renderer, frame: *const Frame, picture: View.Picture, back: *Buffer, width: u32, height: u32) Gpu.Error!void {
    const gpu = &renderer.gpu;
    try renderer.prepare(frame);
    var target: Texture = try .init(gpu, .{ .width = width, .height = height });
    defer target.deinit(gpu);
    try back.reserve(gpu, target.byteCount());
    _ = try gpu.begin();
    try renderer.drawDome(frame);
    target.drawable(gpu);
    try renderer.draw(frame, picture, target.target, width, height);
    target.copyTo(gpu, back);
    try gpu.submit(&.{}, &.{});
    try gpu.wait();
}

/// Both pictures are made from the dome master.
fn drawDome(renderer: *Renderer, frame: *const Frame) Gpu.Error!void {
    if (frame.stale) try renderer.dome.draw(&renderer.gpu, &renderer.pipelines, &renderer.raster, frame.view.look, .round, frame.view.onPicture(frame.lids()));
}

/// The dome is centered if the surface is not square.
fn draw(renderer: *Renderer, frame: *const Frame, picture: View.Picture, target: vk.ImageView, width: u32, height: u32) Gpu.Error!void {
    const gpu = &renderer.gpu;
    if (picture == .audience) {
        try renderer.scene.resize(gpu, width, height);
        try renderer.scene.draw(gpu, &renderer.pipelines, frame.theater, &renderer.dome.picture, frame.lids());
    }
    pass.begin(gpu, .{ .view = target, .width = width, .height = height, .clear = true });
    switch (picture) {
        .dome => renderer.put(&renderer.dome.picture, square(width, height), frame.view.bezel, frame.view.asGlass(frame.lids())),
        .audience => renderer.put(&renderer.scene.picture, .{ .width = @intCast(width), .height = @intCast(height) }, null, .open),
    }
    pass.end(gpu);
}

/// `bezel` is the color outside the circle of a round picture; `lids` are
/// shown as glass over it.
fn put(renderer: *Renderer, picture: *const Texture, box: Box, bezel: ?u32, lids: Lids) void {
    const gpu = &renderer.gpu;
    if (picture.set == .none) return;
    pass.within(gpu, .{ .x = box.x, .y = box.y, .width = @intCast(box.width), .height = @intCast(box.height) });
    var push: shared.PicturePush = .{ .light = if (picture.levels > 1) 1 else 0, .lids = lids };
    if (bezel) |color| {
        for (push.frame[0..3], [_]u5{ 16, 8, 0 }) |*part, shift| part.* = @as(f32, @floatFromInt((color >> shift) & 0xff)) / 255;
        push.pixel = 1 / @as(f32, @floatFromInt(box.width));
    }
    renderer.pipelines.use(gpu, renderer.pipelines.picture, &push, picture);
    gpu.d.vkCmdDraw(gpu.commands, 3, 1, 0, 0);
}
