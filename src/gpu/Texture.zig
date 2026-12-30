//! A picture on the GPU, drawn to or read by shaders.
const std = @import("std");
const vk = @import("vulkan");
const Gpu = @import("Gpu.zig");
const Buffer = @import("Buffer.zig");

const Texture = @This();

pub const color_format: vk.Format = .b8g8r8a8_unorm;
const srgb_format: vk.Format = .b8g8r8a8_srgb;
pub const depth_format: vk.Format = .d32_sfloat;

pub const Options = struct {
    width: u32,
    height: u32,
    format: vk.Format = color_format,
    /// Keep all reduced copies, for `reduce`. Such a picture is drawn to as
    /// usual, but reduced and read as light: averaging coded values would darken
    /// fine detail.
    levels: bool = false,
};

image: vk.Image = .null,
memory: vk.DeviceMemory = .null,
/// `view` has all levels, for shaders; `target` the first, to draw to.
view: vk.ImageView = .null,
target: vk.ImageView = .null,
set: vk.DescriptorSet = .null,
layout: vk.ImageLayout = .undefined,
aspect: vk.ImageAspectFlags = .{ .color = true },
width: u32 = 0,
height: u32 = 0,
levels: u32 = 1,

pub fn init(gpu: *Gpu, options: Options) Gpu.Error!Texture {
    const d = &gpu.d;
    const depth = options.format == depth_format;
    var texture: Texture = .{
        .width = options.width,
        .height = options.height,
        .levels = if (options.levels) std.math.log2_int(u32, @max(options.width, options.height)) + 1 else 1,
        .aspect = if (depth) .{ .depth = true } else .{ .color = true },
    };
    errdefer texture.deinit(gpu);
    const read_format = if (options.levels) srgb_format else options.format;
    texture.image = try Gpu.check(d.createImage(gpu.device, &.{
        .flags = .{ .mutable_format = options.levels },
        .image_type = .@"2d",
        .format = read_format,
        .extent = .{ .width = options.width, .height = options.height, .depth = 1 },
        .mip_levels = texture.levels,
        .array_layers = 1,
        .samples = .{ .@"1" = true },
        .tiling = .optimal,
        .usage = if (depth) .{ .depth_stencil_attachment = true } else .{ .transfer_src = true, .transfer_dst = true, .sampled = true, .color_attachment = true },
        .sharing_mode = .exclusive,
        .initial_layout = .undefined,
    }, null));
    const needs = d.getImageMemoryRequirements(gpu.device, texture.image);
    texture.memory = try gpu.allocate(needs, .{ .device_local = true }, .{});
    try Gpu.check(d.bindImageMemory(gpu.device, texture.image, texture.memory, 0));
    texture.target = try viewOf(gpu, texture.image, options.format, texture.aspect, 1);
    if (depth) return texture;
    texture.view = try viewOf(gpu, texture.image, read_format, texture.aspect, texture.levels);
    try Gpu.check(d.allocateDescriptorSets(gpu.device, &.{
        .descriptor_pool = gpu.descriptor_pool,
        .descriptor_set_count = 1,
        .p_set_layouts = &.{gpu.set_layout},
    }, (&texture.set)[0..1]));
    const read: vk.DescriptorImageInfo = .{ .sampler = gpu.sampler, .image_view = texture.view, .image_layout = .shader_read_only_optimal };
    d.updateDescriptorSets(gpu.device, &.{.{
        .dst_set = texture.set,
        .dst_binding = 0,
        .dst_array_element = 0,
        .descriptor_count = 1,
        .descriptor_type = .combined_image_sampler,
        .p_image_info = @ptrCast(&read),
    }}, null);
    return texture;
}

pub fn viewOf(gpu: *Gpu, image: vk.Image, format: vk.Format, aspect: vk.ImageAspectFlags, levels: u32) Gpu.Error!vk.ImageView {
    return Gpu.check(gpu.d.createImageView(gpu.device, &.{
        .image = image,
        .view_type = .@"2d",
        .format = format,
        .components = .{ .r = .identity, .g = .identity, .b = .identity, .a = .identity },
        .subresource_range = .{ .aspect_mask = aspect, .base_mip_level = 0, .level_count = levels, .base_array_layer = 0, .layer_count = 1 },
    }, null));
}

pub fn deinit(texture: *Texture, gpu: *Gpu) void {
    const d = &gpu.d;
    if (texture.set != .null) d.freeDescriptorSets(gpu.device, gpu.descriptor_pool, &.{texture.set}) catch {};
    d.destroyImageView(gpu.device, texture.view, null);
    d.destroyImageView(gpu.device, texture.target, null);
    d.destroyImage(gpu.device, texture.image, null);
    d.freeMemory(gpu.device, texture.memory, null);
    texture.* = .{};
}

/// Makes some levels of an image ready for `to`, after all earlier work.
pub fn barrier(gpu: *Gpu, image: vk.Image, aspect: vk.ImageAspectFlags, first: u32, levels: u32, from: vk.ImageLayout, to: vk.ImageLayout) void {
    const every: vk.PipelineStageFlags2 = .{ .all_commands = true };
    const change = [_]vk.ImageMemoryBarrier2{.{
        .src_stage_mask = every,
        .src_access_mask = .{ .memory_write = true },
        .dst_stage_mask = every,
        .dst_access_mask = .{ .memory_read = true, .memory_write = true },
        .old_layout = from,
        .new_layout = to,
        .src_queue_family_index = vk.QUEUE_FAMILY_IGNORED,
        .dst_queue_family_index = vk.QUEUE_FAMILY_IGNORED,
        .image = image,
        .subresource_range = .{ .aspect_mask = aspect, .base_mip_level = first, .level_count = levels, .base_array_layer = 0, .layer_count = 1 },
    }};
    gpu.d.cmdPipelineBarrier2(gpu.commands, &.{ .image_memory_barrier_count = 1, .p_image_memory_barriers = &change });
}

/// Prepares all levels for a use. `discard` discards the contents.
pub fn transition(texture: *Texture, gpu: *Gpu, layout: vk.ImageLayout, discard: bool) void {
    barrier(gpu, texture.image, texture.aspect, 0, texture.levels, if (discard) vk.ImageLayout.undefined else texture.layout, layout);
    texture.layout = layout;
}

pub fn drawable(texture: *Texture, gpu: *Gpu) void {
    texture.transition(gpu, if (texture.aspect.depth) vk.ImageLayout.depth_attachment_optimal else vk.ImageLayout.color_attachment_optimal, true);
}

pub fn readable(texture: *Texture, gpu: *Gpu) void {
    texture.transition(gpu, vk.ImageLayout.shader_read_only_optimal, false);
}

/// Fills the reduced copies from the first level and leaves all readable.
pub fn reduce(texture: *Texture, gpu: *Gpu) void {
    const color: vk.ImageAspectFlags = .{ .color = true };
    const source = vk.ImageLayout.transfer_src_optimal;
    const target = vk.ImageLayout.transfer_dst_optimal;
    texture.transition(gpu, target, false);
    for (1..texture.levels) |k| {
        const level: u32 = @intCast(k);
        barrier(gpu, texture.image, color, level - 1, 1, target, source);
        gpu.d.cmdBlitImage(gpu.commands, texture.image, source, texture.image, target, &.{.{
            .src_subresource = .{ .aspect_mask = color, .mip_level = level - 1, .base_array_layer = 0, .layer_count = 1 },
            .src_offsets = .{ .{ .x = 0, .y = 0, .z = 0 }, texture.levelExtent(level - 1) },
            .dst_subresource = .{ .aspect_mask = color, .mip_level = level, .base_array_layer = 0, .layer_count = 1 },
            .dst_offsets = .{ .{ .x = 0, .y = 0, .z = 0 }, texture.levelExtent(level) },
        }}, vk.Filter.linear);
    }
    const readable_layout = vk.ImageLayout.shader_read_only_optimal;
    if (texture.levels > 1) barrier(gpu, texture.image, color, 0, texture.levels - 1, source, readable_layout);
    barrier(gpu, texture.image, color, texture.levels - 1, 1, target, readable_layout);
    texture.layout = readable_layout;
}

fn levelExtent(texture: *const Texture, level: u32) vk.Offset3D {
    const shift: u5 = @intCast(level);
    return .{ .x = @intCast(@max(1, texture.width >> shift)), .y = @intCast(@max(1, texture.height >> shift)), .z = 1 };
}

fn copyRegion(texture: *const Texture) [1]vk.BufferImageCopy {
    return copyRegionOf(texture.width, texture.height, texture.aspect);
}

/// All of an image of that size, without gaps in the buffer.
pub fn copyRegionOf(width: u32, height: u32, aspect: vk.ImageAspectFlags) [1]vk.BufferImageCopy {
    return .{.{
        .buffer_offset = 0,
        .buffer_row_length = 0,
        .buffer_image_height = 0,
        .image_subresource = .{ .aspect_mask = aspect, .mip_level = 0, .base_array_layer = 0, .layer_count = 1 },
        .image_offset = .{ .x = 0, .y = 0, .z = 0 },
        .image_extent = .{ .width = width, .height = height, .depth = 1 },
    }};
}

/// Bytes of the first level, four per pixel.
pub fn byteCount(texture: *const Texture) usize {
    return @as(usize, texture.width) * texture.height * 4;
}

pub fn copyFrom(texture: *Texture, gpu: *Gpu, buffer: *const Buffer) void {
    texture.transition(gpu, vk.ImageLayout.transfer_dst_optimal, true);
    gpu.d.cmdCopyBufferToImage(gpu.commands, buffer.handle, texture.image, texture.layout, &texture.copyRegion());
    texture.readable(gpu);
}

pub fn copyTo(texture: *Texture, gpu: *Gpu, buffer: *const Buffer) void {
    texture.transition(gpu, vk.ImageLayout.transfer_src_optimal, false);
    gpu.d.cmdCopyImageToBuffer(gpu.commands, texture.image, texture.layout, buffer.handle, &texture.copyRegion());
}
