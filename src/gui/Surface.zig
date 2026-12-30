//! Shows the panes through a Vulkan device of the operator window. What GDI
//! draws there appears only once the renderer, another process with pictures
//! in the same window, has gone on: keys showed late, and not at all while it
//! hung.
const std = @import("std");
const Canvas = @import("Canvas.zig");
const Buffer = @import("../gpu/Buffer.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Overlay = @import("../gpu/Overlay.zig");
const Swapchain = @import("../gpu/Swapchain.zig");

const Surface = @This();

pub const Error = Gpu.Error;

gpu: Gpu,
chain: Swapchain,
/// Always has all that the canvas shows.
upload: Buffer = .{ .use = .upload },
/// Something is not on the screen yet. A caller sets it when only what its
/// overlay draws changed.
owed: bool = true,

/// `instance` and `window` are system handles.
pub fn init(instance: ?*anyopaque, window: ?*anyopaque) Error!Surface {
    var gpu: Gpu = try .init(true);
    errdefer gpu.deinit();
    const chain: Swapchain = try .init(&gpu, instance, window, .copies);
    return .{ .gpu = gpu, .chain = chain };
}

/// Call it while the window still exists.
pub fn deinit(surface: *Surface) void {
    surface.chain.deinit(&surface.gpu);
    surface.upload.deinit(&surface.gpu);
    surface.gpu.deinit();
}

/// Shows the canvas if it changed. What cannot be shown now is shown later.
/// Each picture shown is a copy of the whole canvas, so an overlay draws
/// over the canvas alone, never over what it drew before. Anything that it
/// draws from must be ready, and stay so until the next call.
pub fn show(surface: *Surface, canvas: *const Canvas, changed: bool, overlay: ?Overlay) Error!void {
    if (changed) try surface.take(canvas);
    if (!surface.owed) return;
    const gpu = &surface.gpu;
    try gpu.wait();
    const chain = &surface.chain;
    const index = try chain.acquireNext(gpu, canvas.width, canvas.height) orelse return;
    _ = try gpu.begin();
    const picture: Overlay.Picture = .{ .image = chain.images[index], .view = chain.views[index], .width = canvas.width, .height = canvas.height };
    Overlay.fill(gpu, &surface.upload, picture, overlay, .present_src_khr);
    try gpu.submit(&.{chain.image_available}, &.{chain.render_finished[index]});
    try chain.present(gpu, index);
    surface.owed = chain.out_of_date;
}

/// Copies what is new on the canvas.
fn take(surface: *Surface, canvas: *const Canvas) Error!void {
    surface.owed = true;
    try surface.gpu.wait();
    const bytes = std.mem.sliceAsBytes(canvas.pixels);
    const before = surface.upload.handle;
    try surface.upload.reserve(&surface.gpu, bytes.len);
    const parts = if (surface.upload.handle == before) canvas.parts else null;
    for (parts orelse &.{canvas.whole()}) |box| {
        const seen = canvas.within(box);
        for (seen.top..seen.bottom) |y| {
            const from = (y * canvas.width + seen.left) * 4;
            const to = (y * canvas.width + seen.right) * 4;
            if (to > from) @memcpy(surface.upload.bytes[from..to], bytes[from..to]);
        }
    }
}
