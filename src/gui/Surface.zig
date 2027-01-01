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
swapchain: Swapchain,
/// Always has all that the canvas shows.
upload: Buffer = .{ .use = .upload },
/// Something is not on the screen yet. A caller sets it when only what its
/// overlay draws changed.
needs_present: bool = true,

/// `instance` and `window` are system handles.
pub fn init(instance: ?*anyopaque, window: ?*anyopaque) Error!Surface {
    var gpu: Gpu = try .init(true);
    errdefer gpu.deinit();
    const chain: Swapchain = try .init(&gpu, instance, window, .copies);
    return .{ .gpu = gpu, .swapchain = chain };
}

/// Call it while the window still exists.
pub fn deinit(surface: *Surface) void {
    surface.swapchain.deinit(&surface.gpu);
    surface.upload.deinit(&surface.gpu);
    surface.gpu.deinit();
}

/// Shows the canvas if it changed. What cannot be shown now is shown later.
/// Each picture shown is a copy of the whole canvas, so an overlay draws
/// over the canvas alone, never over what it drew before. Anything that it
/// draws from must be ready, and stay so until the next call.
pub fn show(surface: *Surface, canvas: *const Canvas, changed: bool, overlay: ?Overlay) Error!void {
    if (changed) try surface.copyCanvas(canvas);
    if (!surface.needs_present) return;
    const gpu = &surface.gpu;
    try gpu.wait();
    const chain = &surface.swapchain;
    const index = try chain.acquireNext(gpu, canvas.width, canvas.height) orelse return;
    _ = try gpu.begin();
    const picture: Overlay.Picture = .{ .image = chain.images[index], .view = chain.views[index], .width = canvas.width, .height = canvas.height };
    Overlay.fill(gpu, &surface.upload, picture, overlay, .present_src_khr);
    try gpu.submit(&.{chain.image_available}, &.{chain.render_finished[index]});
    try chain.present(gpu, index);
    surface.needs_present = chain.out_of_date;
}

/// Copies what is new on the canvas.
fn copyCanvas(surface: *Surface, canvas: *const Canvas) Error!void {
    surface.needs_present = true;
    try surface.gpu.wait();
    const bytes = std.mem.sliceAsBytes(canvas.pixels);
    const old_handle = surface.upload.handle;
    try surface.upload.reserve(&surface.gpu, bytes.len);
    const boxes = if (surface.upload.handle == old_handle) canvas.updated_boxes else null;
    for (boxes orelse &.{canvas.bounds()}) |box| {
        const visible = canvas.clipToCanvas(box);
        for (visible.top..visible.bottom) |y| {
            const from = (y * canvas.width + visible.left) * 4;
            const to = (y * canvas.width + visible.right) * 4;
            if (to > from) @memcpy(surface.upload.bytes[from..to], bytes[from..to]);
        }
    }
}
