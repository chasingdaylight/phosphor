//! Draws the pictures of the show on the GPU: the dome master and the
//! theater view. Of the operator window it knows only how large each is
//! there.
const std = @import("std");
const Box = @import("../gui/Box.zig");
const View = @import("../gui/View.zig");
const theme = @import("../gui/theme.zig");
const square = @import("../gui/layout.zig").square;
const Buffer = @import("../gpu/Buffer.zig");
const Dome = @import("../gpu/Dome.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Pipelines = @import("../gpu/Pipelines.zig");
const lettering = @import("../gpu/lettering.zig");
const letter_drawing = @import("../render/lettering.zig");
const Scene = @import("../gpu/Scene.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const Texture = @import("../gpu/Texture.zig");
const pass = @import("../gpu/pass.zig");
const shared = @import("../gpu/shared.zig");
const Lids = @import("../gpu/cover.zig").Lids;
const vk = @import("vulkan");
const Raster = @import("../render/Raster.zig");
const Painter = @import("../show/paint.zig").Painter;
const Stage = @import("../show/Stage.zig");
const Theater = @import("../theater/Theater.zig");

const Preview = @import("Preview.zig");

const Renderer = @This();

/// What a frame is made of.
pub const Frame = struct {
    stage: *const Stage,
    view: *const View,
    /// The dome master differs from that of the last frame shown.
    stale: bool,

    fn lids(frame: *const Frame) Lids {
        return .at(frame.stage.cover.opening);
    }
};

/// A surface that a picture is shown on.
pub const Target = struct {
    chain: *Swapchain,
    sight: Sight,

    /// What it shows, and how.
    pub const Sight = struct {
        picture: View.Picture,
        width: u32,
        height: u32,
        /// Has the visitor for the theater view.
        theater: *Theater,
        kind: Kind = .shared,

        /// In the operator window, or in a window of its own.
        pub const Kind = enum { shared, separate, separate_full };

        fn seesPreview(sight: *const Sight) bool {
            return sight.picture == .theater and sight.theater.seesPreview();
        }
    };
};

gpu: Gpu,
pipelines: Pipelines,
raster: Raster,
painter: Painter,
dome: Dome,
preview: Preview,
/// The lettering of the projector.
letters: Texture,
/// For the operator window and the separate one: each has a size of its own.
scenes: [2]Scene = .{ .{}, .{} },

/// `size` is that of the dome master, whatever size it is shown at.
pub fn init(gpa: std.mem.Allocator, io: std.Io, size: u32, for_window: bool) Gpu.Error!Renderer {
    const covered = try gpa.create([letter_drawing.pixels]u8);
    defer gpa.destroy(covered);
    // While the driver starts, which takes longer.
    var drawn = io.async(letter_drawing.draw, .{covered});
    defer drawn.await(io);
    var gpu: Gpu = try .init(for_window);
    errdefer gpu.deinit();
    var pipelines: Pipelines = try .init(&gpu, io);
    errdefer pipelines.deinit(&gpu);
    const raster: Raster = .collector(gpa, io, size);
    var dome: Dome = try .init(&gpu, &raster, true);
    errdefer dome.deinit(&gpu);
    var preview: Preview = try .init(gpa, io, &gpu);
    errdefer preview.deinit(&gpu);
    drawn.await(io);
    return .{ .letters = try lettering.load(&gpu, covered), .gpu = gpu, .pipelines = pipelines, .raster = raster, .painter = .init(gpa, size), .dome = dome, .preview = preview };
}

pub fn deinit(renderer: *Renderer) void {
    const gpu = &renderer.gpu;
    gpu.d.deviceWaitIdle(gpu.device) catch {};
    for (&renderer.scenes) |*scene| scene.deinit(gpu);
    renderer.dome.deinit(gpu);
    renderer.preview.deinit(gpu);
    renderer.letters.deinit(gpu);
    renderer.raster.deinit();
    renderer.painter.deinit();
    renderer.pipelines.deinit(gpu);
    gpu.deinit();
}

/// The work of the processor, the marks on the dome, while the GPU may still
/// be busy with the last frame. `previewed`: someone sees the monitor.
fn prepare(renderer: *Renderer, frame: *const Frame, previewed: bool) error{OutOfMemory}!void {
    if (frame.stale) renderer.preview.stale = true;
    if (!previewed) return renderer.paint(frame);
    const io = renderer.raster.io;
    var other = io.async(Preview.paint, .{ &renderer.preview, frame.stage });
    const result = renderer.paint(frame);
    try other.await(io);
    return result;
}

fn paint(renderer: *Renderer, frame: *const Frame) error{OutOfMemory}!void {
    if (!frame.stale) return;
    renderer.painter.setBeam(frame.view.beam_width, frame.view.defocus);
    try renderer.painter.paint(&renderer.raster, frame.stage);
}

/// Shows a frame on the surfaces that accept one now. False if none does;
/// then the frame is still `stale`.
pub fn show(renderer: *Renderer, frame: *const Frame, targets: []const Target) Gpu.Error!bool {
    const gpu = &renderer.gpu;
    var previewed = false;
    for (targets) |target| previewed = previewed or target.sight.seesPreview();
    try renderer.prepare(frame, previewed);
    try gpu.wait();
    const Ready = struct { target: Target, index: u32 };
    var ready: [Gpu.max_semaphores]Ready = undefined;
    var free: [Gpu.max_semaphores]vk.Semaphore = undefined;
    var drawn: [Gpu.max_semaphores]vk.Semaphore = undefined;
    var count: usize = 0;
    for (targets) |target| {
        const index = try target.chain.acquireNext(gpu, target.sight.width, target.sight.height) orelse continue;
        ready[count] = .{ .target = target, .index = index };
        free[count] = target.chain.image_available;
        drawn[count] = target.chain.render_finished[index];
        count += 1;
    }
    if (count == 0) {
        // The marks must be prepared again.
        renderer.raster.clearMarks();
        return false;
    }
    _ = try gpu.begin();
    try renderer.drawDome(frame, previewed);
    const color: vk.ImageAspectFlags = .{ .color = true };
    const drawing = vk.ImageLayout.color_attachment_optimal;
    for (ready[0..count]) |it| {
        const target = it.target;
        const image = target.chain.images[it.index];
        Texture.barrier(gpu, image, color, 0, 1, vk.ImageLayout.undefined, drawing);
        try renderer.draw(frame, &target.sight, target.chain.views[it.index]);
        Texture.barrier(gpu, image, color, 0, 1, drawing, vk.ImageLayout.present_src_khr);
    }
    try gpu.submit(free[0..count], drawn[0..count]);
    for (ready[0..count]) |it| try it.target.chain.present(gpu, it.index);
    return true;
}

/// Draws a picture into `back` instead, four bytes per pixel.
pub fn shoot(renderer: *Renderer, frame: *const Frame, sight: *const Target.Sight, back: *Buffer) Gpu.Error!void {
    const gpu = &renderer.gpu;
    const previewed = sight.seesPreview();
    try renderer.prepare(frame, previewed);
    var target: Texture = try .init(gpu, .{ .width = sight.width, .height = sight.height });
    defer target.deinit(gpu);
    try back.reserve(gpu, target.byteCount());
    _ = try gpu.begin();
    try renderer.drawDome(frame, previewed);
    target.drawable(gpu);
    try renderer.draw(frame, sight, target.target);
    target.copyTo(gpu, back);
    try gpu.submit(&.{}, &.{});
    try gpu.wait();
}

/// Both pictures are made from the dome master.
fn drawDome(renderer: *Renderer, frame: *const Frame, previewed: bool) Gpu.Error!void {
    if (previewed) try renderer.preview.draw(&renderer.gpu, &renderer.pipelines);
    if (frame.stale) try renderer.dome.draw(&renderer.gpu, &renderer.pipelines, &renderer.raster, frame.view.look, .round, frame.view.onPicture(frame.lids()));
}

/// The dome is centered if the surface is not square.
fn draw(renderer: *Renderer, frame: *const Frame, sight: *const Target.Sight, target: vk.ImageView) Gpu.Error!void {
    const gpu = &renderer.gpu;
    const width, const height = .{ sight.width, sight.height };
    const scene = &renderer.scenes[@intFromBool(sight.kind != .shared)];
    if (sight.picture == .theater) {
        try scene.resize(gpu, width, height);
        try scene.draw(gpu, &renderer.pipelines, sight.theater, &renderer.dome.picture, &renderer.preview.dome.picture, &renderer.letters, frame.lids(), .{ .house = frame.stage.house, .cove = frame.stage.cove.light(), .strobe = frame.stage.strobe.light() });
    }
    pass.begin(gpu, .{ .view = target, .width = width, .height = height, .clear = true });
    switch (sight.picture) {
        .dome => {
            const bezel, const lids: Lids, const glass = switch (sight.kind) {
                .shared => .{ frame.view.bezel, frame.view.asGlass(frame.lids()), true },
                .separate => .{ theme.bezel, frame.lids(), true },
                // It may be the picture of a projector.
                .separate_full => .{ null, frame.lids(), false },
            };
            renderer.put(&renderer.dome.picture, square(width, height), bezel, lids, glass);
        },
        .theater => renderer.put(&scene.picture, .{ .width = @intCast(width), .height = @intCast(height) }, null, .open, true),
    }
    pass.end(gpu);
}

/// `bezel` is the color outside the circle of a round picture; `lids` are
/// shown over it, as glass or black.
fn put(renderer: *Renderer, picture: *const Texture, box: Box, bezel: ?u32, lids: Lids, glass: bool) void {
    const gpu = &renderer.gpu;
    if (picture.set == .null) return;
    pass.setArea(gpu, .{ .x = box.x, .y = box.y, .width = @intCast(box.width), .height = @intCast(box.height) });
    var push: shared.PicturePush = .{ .light = if (picture.levels > 1) 1 else 0, .lids = lids, .black = if (glass) 0 else 1 };
    if (bezel) |color| {
        for (push.frame[0..3], [_]u5{ 16, 8, 0 }) |*part, shift| part.* = @as(f32, @floatFromInt((color >> shift) & 0xff)) / 255;
        push.pixel = 1 / @as(f32, @floatFromInt(box.width));
    }
    renderer.pipelines.use(gpu, .picture, &push, picture);
    gpu.d.cmdDraw(gpu.commands, 3, 1, 0, 0);
}
