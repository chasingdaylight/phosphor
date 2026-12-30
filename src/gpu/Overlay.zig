//! What a caller draws over a picture that was copied from a buffer, before
//! the picture is shown or read back.
const vk = @import("vulkan");
const Buffer = @import("Buffer.zig");
const Gpu = @import("Gpu.zig");
const Texture = @import("Texture.zig");
const pass = @import("pass.zig");

const Overlay = @This();

context: *anyopaque,
/// Records the drawing to `target`, which has the copy and is laid out as a
/// color attachment. No pass has begun, and none may be left open.
draw: *const fn (context: *anyopaque, gpu: *Gpu, target: pass.Target) void,

/// A picture of `Texture.color_format`, with a view to draw to.
pub const Picture = struct { image: vk.Image, view: vk.ImageView, width: u32, height: u32 };

/// Records the copy of `pixels` to all of a picture, whose contents are
/// lost, then the drawing of the overlay, and leaves the picture laid out as
/// `last`. Without an overlay, the picture is never laid out to be drawn to.
pub fn fill(gpu: *Gpu, pixels: *const Buffer, picture: Picture, overlay: ?Overlay, last: vk.ImageLayout) void {
    const color: vk.ImageAspectFlags = .{ .color = true };
    var layout: vk.ImageLayout = .transfer_dst_optimal;
    Texture.barrier(gpu, picture.image, color, 0, 1, .undefined, layout);
    gpu.d.cmdCopyBufferToImage(gpu.commands, pixels.handle, picture.image, layout, &Texture.copyRegionOf(picture.width, picture.height, color));
    if (overlay) |it| {
        Texture.barrier(gpu, picture.image, color, 0, 1, layout, .color_attachment_optimal);
        layout = .color_attachment_optimal;
        it.draw(it.context, gpu, .{ .view = picture.view, .width = picture.width, .height = picture.height });
    }
    if (layout != last) Texture.barrier(gpu, picture.image, color, 0, 1, layout, last);
}
