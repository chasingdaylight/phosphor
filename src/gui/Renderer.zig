//! Puts the window's picture together on the GPU: the panes, the dome
//! master and the audience's view.
const std = @import("std");
const App = @import("App.zig");
const Screen = @import("Screen.zig");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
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

const Renderer = @This();

/// Of `Canvas.parts`.
const most_parts = Screen.most_parts;

gpu: Gpu,
pipelines: Pipelines,
raster: Raster,
painter: Painter,
dome: Dome,
scene: Scene = .{},
panes: Texture = .{},
upload: Buffer = .{ .use = .upload },

/// `size` is the dome master's, whatever size it is shown at.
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
    renderer.upload.deinit(gpu);
    renderer.panes.deinit(gpu);
    renderer.scene.deinit(gpu);
    renderer.dome.deinit(gpu);
    renderer.raster.deinit();
    renderer.pipelines.deinit(gpu);
    gpu.deinit();
}

/// Does the processor's part, while the GPU may still be at the last
/// frame: the changed panes, if any, and the marks on the dome.
fn prepare(renderer: *Renderer, app: *App) error{OutOfMemory}!?*Canvas {
    if (app.stale) {
        renderer.painter.setBeam(app.theater.settings.beamWidth(), app.defocus);
        try renderer.painter.paint(&renderer.raster, &app.player.stage);
    }
    return app.draw();
}

/// Shows a frame in the window. False if it cannot be shown now.
pub fn show(renderer: *Renderer, app: *App, chain: *Swapchain, width: u32, height: u32) Gpu.Error!bool {
    const gpu = &renderer.gpu;
    const changed = try renderer.prepare(app);
    try gpu.wait();
    const index = try chain.next(gpu, width, height) orelse {
        // What was prepared is needed again.
        renderer.raster.forget();
        app.touched = true;
        return false;
    };
    _ = try gpu.begin();
    try renderer.record(app, changed);
    const color = vk.VK_IMAGE_ASPECT_COLOR_BIT;
    const drawing = vk.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
    Texture.barrier(gpu, chain.images[index], color, 0, 1, vk.VK_IMAGE_LAYOUT_UNDEFINED, drawing);
    renderer.compose(app, chain.views[index], width, height);
    Texture.barrier(gpu, chain.images[index], color, 0, 1, drawing, vk.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR);
    try gpu.submit(chain.free, chain.drawn[index]);
    try chain.show(gpu, index);
    return true;
}

/// Draws a frame into `back` instead, four bytes per pixel.
pub fn shoot(renderer: *Renderer, app: *App, back: *Buffer, width: u32, height: u32) Gpu.Error!void {
    const gpu = &renderer.gpu;
    const changed = try renderer.prepare(app);
    var target: Texture = try .init(gpu, .{ .width = width, .height = height });
    defer target.deinit(gpu);
    try back.reserve(gpu, target.byteCount());
    _ = try gpu.begin();
    try renderer.record(app, changed);
    target.drawable(gpu);
    renderer.compose(app, target.target, width, height);
    target.copyTo(gpu, back);
    try gpu.submit(.none, .none);
    try gpu.wait();
}

/// Everything that is drawn before the window's own picture.
fn record(renderer: *Renderer, app: *App, changed: ?*Canvas) Gpu.Error!void {
    const gpu = &renderer.gpu;
    if (app.stale) try renderer.dome.draw(gpu, &renderer.pipelines, &renderer.raster, app.lookNow(), .round, app.lidsOnPicture());
    app.stale = false;
    if (changed) |canvas| {
        if (renderer.panes.width != canvas.width or renderer.panes.height != canvas.height) {
            renderer.panes.deinit(gpu);
            renderer.panes = try .init(gpu, .{ .width = canvas.width, .height = canvas.height });
            canvas.parts = null;
        }
        try renderer.sendPanes(canvas);
    }
    if (app.audienceBox()) |box| {
        try renderer.scene.resize(gpu, @intCast(box.width), @intCast(box.height));
        try renderer.scene.draw(gpu, &renderer.pipelines, &app.theater, &renderer.dome.picture, app.lids());
    }
}

/// Only what was drawn anew: the clock and the dials change with every
/// frame, and all of a large window would take its time.
fn sendPanes(renderer: *Renderer, canvas: *const Canvas) Gpu.Error!void {
    const gpu = &renderer.gpu;
    const bytes = std.mem.sliceAsBytes(canvas.pixels);
    try renderer.upload.reserve(gpu, bytes.len);
    const boxes = canvas.parts orelse {
        @memcpy(renderer.upload.bytes[0..bytes.len], bytes);
        return renderer.panes.copyFrom(gpu, &renderer.upload);
    };
    var parts: [most_parts]Texture.Part = undefined;
    var count: usize = 0;
    for (boxes[0..@min(boxes.len, most_parts)]) |box| {
        const seen = canvas.within(box);
        if (seen.left == seen.right or seen.top == seen.bottom) continue;
        for (seen.top..seen.bottom) |y| {
            const from = (y * canvas.width + seen.left) * 4;
            const to = (y * canvas.width + seen.right) * 4;
            @memcpy(renderer.upload.bytes[from..to], bytes[from..to]);
        }
        parts[count] = .{ .x = seen.left, .y = seen.top, .width = seen.right - seen.left, .height = seen.bottom - seen.top };
        count += 1;
    }
    if (count > 0) renderer.panes.copyPartsFrom(gpu, &renderer.upload, parts[0..count]);
}

fn compose(renderer: *Renderer, app: *App, view: vk.ImageView, width: u32, height: u32) void {
    const gpu = &renderer.gpu;
    pass.begin(gpu, .{ .view = view, .width = width, .height = height, .clear = true });
    renderer.put(&renderer.panes, .{ .width = @intCast(width), .height = @intCast(height) }, null, .open);
    if (app.domeBox()) |box| renderer.put(&renderer.dome.picture, box, app.bezel(), if (app.full == .none) app.lids() else .open);
    if (app.audienceBox()) |box| renderer.put(&renderer.scene.picture, box, null, .open);
    pass.end(gpu);
}

/// `bezel` colors what is outside the circle of a round picture; `lids`
/// are shown as glass over it.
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
