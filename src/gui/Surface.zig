//! Shows the panes through a Vulkan device of the operator window. What GDI
//! draws there appears only once the renderer, another process with pictures
//! in the same window, has gone on: keys showed late, and not at all while it
//! hung.
const std = @import("std");
const Canvas = @import("Canvas.zig");
const Buffer = @import("../gpu/Buffer.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const Texture = @import("../gpu/Texture.zig");

const Surface = @This();

pub const Error = Gpu.Error;

gpu: Gpu,
chain: Swapchain,
/// Always has all that the canvas shows.
upload: Buffer = .{ .use = .upload },
/// Something is not on the screen yet.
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
pub fn show(surface: *Surface, canvas: *const Canvas, changed: bool) Error!void {
    if (changed) try surface.take(canvas);
    if (!surface.owed) return;
    const gpu = &surface.gpu;
    try gpu.wait();
    const chain = &surface.chain;
    const index = try chain.next(gpu, canvas.width, canvas.height) orelse return;
    _ = try gpu.begin();
    const image = chain.images[index];
    Texture.barrier(gpu, image, .{ .color = true }, 0, 1, .undefined, .transfer_dst_optimal);
    gpu.d.cmdCopyBufferToImage(gpu.commands, surface.upload.handle, image, .transfer_dst_optimal, &Texture.wholeOf(canvas.width, canvas.height, .{ .color = true }));
    Texture.barrier(gpu, image, .{ .color = true }, 0, 1, .transfer_dst_optimal, .present_src_khr);
    try gpu.submit(&.{chain.free}, &.{chain.drawn[index]});
    try chain.show(gpu, index);
    surface.owed = chain.stale;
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
