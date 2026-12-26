//! Drawing to one picture, or a part of it.
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");

pub const Area = struct { x: i32 = 0, y: i32 = 0, width: u32, height: u32 };

pub const Target = struct {
    view: vk.ImageView,
    width: u32,
    height: u32,
    depth: vk.ImageView = .none,
    /// Black at first; otherwise what is there is kept.
    clear: bool = false,
};

pub fn begin(gpu: *Gpu, target: Target) void {
    const colors = [_]vk.RenderingAttachmentInfo{.{
        .image_view = target.view,
        .image_layout = vk.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        .load_op = if (target.clear) vk.VK_ATTACHMENT_LOAD_OP_CLEAR else vk.VK_ATTACHMENT_LOAD_OP_LOAD,
        .store_op = vk.VK_ATTACHMENT_STORE_OP_STORE,
        .clear_value = .{ .color = .{ .float32 = .{ 0, 0, 0, 1 } } },
    }};
    const depth: vk.RenderingAttachmentInfo = .{
        .image_view = target.depth,
        .image_layout = vk.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
        .load_op = vk.VK_ATTACHMENT_LOAD_OP_CLEAR,
        .store_op = vk.VK_ATTACHMENT_STORE_OP_DONT_CARE,
        .clear_value = .{ .depth_stencil = .{ .depth = 1 } },
    };
    gpu.d.vkCmdBeginRendering(gpu.commands, &.{
        .render_area = .{ .extent = .{ .width = target.width, .height = target.height } },
        .layer_count = 1,
        .color_attachment_count = 1,
        .p_color_attachments = &colors,
        .p_depth_attachment = if (target.depth != .none) &depth else null,
    });
    within(gpu, .{ .width = target.width, .height = target.height });
}

/// Limits what follows to an area, which it fills.
pub fn within(gpu: *Gpu, area: Area) void {
    gpu.d.vkCmdSetViewport(gpu.commands, 0, 1, &.{.{
        .x = @floatFromInt(area.x),
        .y = @floatFromInt(area.y),
        .width = @floatFromInt(area.width),
        .height = @floatFromInt(area.height),
        .max_depth = 1,
    }});
    gpu.d.vkCmdSetScissor(gpu.commands, 0, 1, &.{.{
        .offset = .{ .x = area.x, .y = area.y },
        .extent = .{ .width = area.width, .height = area.height },
    }});
}

pub fn end(gpu: *Gpu) void {
    gpu.d.vkCmdEndRendering(gpu.commands);
}
