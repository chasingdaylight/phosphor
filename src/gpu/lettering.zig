//! The lettering of the projector on the GPU.
const drawing = @import("../render/lettering.zig");
const size = @import("../constants/projector_mark.zig").picture;
const Buffer = @import("Buffer.zig");
const Gpu = @import("Gpu.zig");
const Texture = @import("Texture.zig");

/// Loads what `drawing.draw` made, with its reduced copies. No frame may be in
/// progress.
pub fn load(gpu: *Gpu, covered: *const [drawing.pixels]u8) Gpu.Error!Texture {
    var texture: Texture = try .init(gpu, .{ .width = size.columns, .height = size.rows, .levels = true });
    errdefer texture.deinit(gpu);
    var upload: Buffer = .{ .use = .upload };
    defer upload.deinit(gpu);
    try upload.reserve(gpu, texture.byteCount());
    // Only the alpha of such a picture is read as it is, not as a coded value.
    for (upload.items([4]u8)[0..covered.len], covered) |*to, part| to.* = .{ 255, 255, 255, part };
    _ = try gpu.begin();
    texture.copyFrom(gpu, &upload);
    texture.reduce(gpu);
    try gpu.submit(&.{}, &.{});
    try gpu.wait();
    return texture;
}
