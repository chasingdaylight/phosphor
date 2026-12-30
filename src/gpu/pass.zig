//! Drawing to one picture or a part of it.
const vk = @import("vulkan");
const Gpu = @import("Gpu.zig");

pub const Area = struct { x: i32 = 0, y: i32 = 0, width: u32, height: u32 };

pub const Target = struct {
    view: vk.ImageView,
    width: u32,
    height: u32,
    depth: vk.ImageView = .null,
    /// Starts black; otherwise keeps the contents.
    clear: bool = false,
};

pub fn begin(gpu: *Gpu, target: Target) void {
    const colors = [_]vk.RenderingAttachmentInfo{.{
        .image_view = target.view,
        .image_layout = .color_attachment_optimal,
        .resolve_mode = .{},
        .resolve_image_layout = .undefined,
        .load_op = if (target.clear) .clear else .load,
        .store_op = .store,
        .clear_value = .{ .color = .{ .float_32 = .{ 0, 0, 0, 1 } } },
    }};
    const depth: vk.RenderingAttachmentInfo = .{
        .image_view = target.depth,
        .image_layout = .depth_attachment_optimal,
        .resolve_mode = .{},
        .resolve_image_layout = .undefined,
        .load_op = .clear,
        .store_op = .dont_care,
        .clear_value = .{ .depth_stencil = .{ .depth = 1, .stencil = 0 } },
    };
    gpu.d.cmdBeginRendering(gpu.commands, &.{
        .render_area = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = target.width, .height = target.height } },
        .layer_count = 1,
        .view_mask = 0,
        .color_attachment_count = 1,
        .p_color_attachments = &colors,
        .p_depth_attachment = if (target.depth != .null) &depth else null,
    });
    setArea(gpu, .{ .width = target.width, .height = target.height });
}

/// Limits further drawing to an area, which it fills.
pub fn setArea(gpu: *Gpu, area: Area) void {
    gpu.d.cmdSetViewport(gpu.commands, 0, &.{.{
        .x = @floatFromInt(area.x),
        .y = @floatFromInt(area.y),
        .width = @floatFromInt(area.width),
        .height = @floatFromInt(area.height),
        .min_depth = 0,
        .max_depth = 1,
    }});
    gpu.d.cmdSetScissor(gpu.commands, 0, &.{.{
        .offset = .{ .x = area.x, .y = area.y },
        .extent = .{ .width = area.width, .height = area.height },
    }});
}

pub fn end(gpu: *Gpu) void {
    gpu.d.cmdEndRendering(gpu.commands);
}
