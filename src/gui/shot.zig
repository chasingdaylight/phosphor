//! The window as a picture, without opening it: the panes, with the
//! pictures of the renderer in their places. For `--shot` and for the
//! pictures of the documentation.
const std = @import("std");
const vk = @import("vulkan");
const App = @import("App.zig");
const Canvas = @import("Canvas.zig");
const View = @import("View.zig");
const Rows = @import("../cli/frames.zig").Rows;
const Buffer = @import("../gpu/Buffer.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Overlay = @import("../gpu/Overlay.zig");
const Texture = @import("../gpu/Texture.zig");
const Renderer = @import("../renderer/Renderer.zig");
const png = @import("../render/png.zig");

pub const Error = App.Error || Gpu.Error;

/// Draws the window as it is now. `readback` takes the pictures of the
/// renderer on their way. Null before the first `resize` of the window.
pub fn draw(app: *App, renderer: ?*Renderer, readback: *Buffer) Error!?*Canvas {
    app.panes_need_redraw = true;
    const canvas = try app.draw() orelse return null;
    const it = renderer orelse return canvas;
    const view = app.view();
    var frame: Renderer.Frame = .{ .stage = &app.player.stage, .view = &view, .needs_redraw = true };
    for (std.enums.values(View.Picture)) |picture| {
        const box = view.box(picture) orelse continue;
        try it.renderToBuffer(&frame, &.{ .picture = picture, .width = @intCast(box.width), .height = @intCast(box.height), .theater = &app.theater }, readback);
        canvas.put(box, readback.bytes[0..@intCast(box.width * box.height * 4)]);
        frame.needs_redraw = false;
    }
    if (app.full == .none) app.screen.?.writeClocks();
    return canvas;
}

/// Draws on the GPU over a canvas, as `Surface.show` does in a window: the
/// canvas then has the result. The GPU must be idle, and what the overlay
/// draws from ready.
pub fn drawOver(gpu: *Gpu, canvas: *Canvas, overlay: Overlay) Gpu.Error!void {
    var texture: Texture = try .init(gpu, .{ .width = canvas.width, .height = canvas.height });
    defer texture.deinit(gpu);
    var upload: Buffer = .{ .use = .upload };
    defer upload.deinit(gpu);
    var readback: Buffer = .{ .use = .download };
    defer readback.deinit(gpu);
    canvas.sync();
    const bytes = std.mem.sliceAsBytes(canvas.pixels);
    try upload.reserve(gpu, bytes.len);
    try readback.reserve(gpu, bytes.len);
    @memcpy(upload.bytes[0..bytes.len], bytes);
    _ = try gpu.begin();
    const layout = vk.ImageLayout.color_attachment_optimal;
    Overlay.fill(gpu, &upload, .{ .image = texture.image, .view = texture.target, .width = canvas.width, .height = canvas.height }, overlay, layout);
    texture.layout = layout;
    texture.copyTo(gpu, &readback);
    try gpu.submit(&.{}, &.{});
    try gpu.wait();
    canvas.put(canvas.bounds(), readback.bytes[0..bytes.len]);
}

pub const SaveError = std.Io.File.OpenError || std.Io.Writer.Error || error{OutOfMemory};

/// Writes a canvas as a PNG file of that name.
pub fn save(gpa: std.mem.Allocator, io: std.Io, path: []const u8, canvas: *const Canvas) SaveError!void {
    var file = try std.Io.Dir.cwd().createFile(io, path, .{});
    defer file.close(io);
    var buffer: [1 << 16]u8 = undefined;
    var writer = file.writerStreaming(io, &buffer);
    try encode(gpa, &writer.interface, canvas);
    try writer.interface.flush();
}

/// Writes a canvas as a PNG file.
pub fn encode(gpa: std.mem.Allocator, out: *std.Io.Writer, canvas: *const Canvas) (std.Io.Writer.Error || error{OutOfMemory})!void {
    const rows: Rows = .{ .pixels = std.mem.sliceAsBytes(canvas.pixels), .width = canvas.width };
    try png.encode(gpa, out, canvas.width, canvas.height, &rows);
}
