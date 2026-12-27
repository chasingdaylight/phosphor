//! A picture on the GPU, drawn to or read by shaders.
const std = @import("std");
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");
const Buffer = @import("Buffer.zig");

const Texture = @This();

pub const color_format = vk.VK_FORMAT_B8G8R8A8_UNORM;
const light_format = vk.VK_FORMAT_B8G8R8A8_SRGB;
pub const depth_format = vk.VK_FORMAT_D32_SFLOAT;

pub const Options = struct {
    width: u32,
    height: u32,
    format: vk.Format = color_format,
    /// With all its reduced copies, for `reduce`. Such a picture is
    /// drawn to as usual, but reduced and read as light, not as its
    /// coded values, which would darken what is fine.
    levels: bool = false,
};

image: vk.Image = .none,
memory: vk.DeviceMemory = .none,
/// All levels, for shaders; the first, to draw to.
view: vk.ImageView = .none,
target: vk.ImageView = .none,
set: vk.DescriptorSet = .none,
layout: vk.ImageLayout = vk.VK_IMAGE_LAYOUT_UNDEFINED,
aspect: vk.ImageAspectFlags = vk.VK_IMAGE_ASPECT_COLOR_BIT,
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
        .aspect = if (depth) vk.VK_IMAGE_ASPECT_DEPTH_BIT else vk.VK_IMAGE_ASPECT_COLOR_BIT,
    };
    errdefer texture.deinit(gpu);
    const read_format = if (options.levels) light_format else options.format;
    const copied = vk.VK_IMAGE_USAGE_TRANSFER_SRC_BIT | vk.VK_IMAGE_USAGE_TRANSFER_DST_BIT;
    const drawn = vk.VK_IMAGE_USAGE_SAMPLED_BIT | vk.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
    try Gpu.check(d.vkCreateImage(gpu.device, &.{
        .flags = if (options.levels) vk.VK_IMAGE_CREATE_MUTABLE_FORMAT_BIT else 0,
        .image_type = vk.VK_IMAGE_TYPE_2D,
        .format = read_format,
        .extent = .{ .width = options.width, .height = options.height, .depth = 1 },
        .mip_levels = texture.levels,
        .array_layers = 1,
        .samples = vk.VK_SAMPLE_COUNT_1_BIT,
        .tiling = vk.VK_IMAGE_TILING_OPTIMAL,
        .usage = if (depth) vk.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT else copied | drawn,
    }, null, &texture.image));
    var needs: vk.MemoryRequirements = .{};
    d.vkGetImageMemoryRequirements(gpu.device, texture.image, &needs);
    texture.memory = try gpu.allocate(needs, vk.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, 0);
    try Gpu.check(d.vkBindImageMemory(gpu.device, texture.image, texture.memory, 0));
    texture.target = try viewOf(gpu, texture.image, options.format, texture.aspect, 1);
    if (depth) return texture;
    texture.view = try viewOf(gpu, texture.image, read_format, texture.aspect, texture.levels);
    try Gpu.check(d.vkAllocateDescriptorSets(gpu.device, &.{
        .descriptor_pool = gpu.sets,
        .descriptor_set_count = 1,
        .p_set_layouts = &.{gpu.set_layout},
    }, (&texture.set)[0..1]));
    const read: vk.DescriptorImageInfo = .{ .sampler = gpu.sampler, .image_view = texture.view, .image_layout = vk.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
    d.vkUpdateDescriptorSets(gpu.device, 1, &.{.{
        .dst_set = texture.set,
        .descriptor_count = 1,
        .descriptor_type = vk.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
        .p_image_info = @ptrCast(&read),
    }}, 0, &.{});
    return texture;
}

pub fn viewOf(gpu: *Gpu, image: vk.Image, format: vk.Format, aspect: vk.ImageAspectFlags, levels: u32) Gpu.Error!vk.ImageView {
    var view: vk.ImageView = .none;
    try Gpu.check(gpu.d.vkCreateImageView(gpu.device, &.{
        .image = image,
        .view_type = vk.VK_IMAGE_VIEW_TYPE_2D,
        .format = format,
        .subresource_range = .{ .aspect_mask = aspect, .level_count = levels, .layer_count = 1 },
    }, null, &view));
    return view;
}

pub fn deinit(texture: *Texture, gpu: *Gpu) void {
    const d = &gpu.d;
    if (texture.set != .none) _ = d.vkFreeDescriptorSets(gpu.device, gpu.sets, 1, &.{texture.set});
    d.vkDestroyImageView(gpu.device, texture.view, null);
    d.vkDestroyImageView(gpu.device, texture.target, null);
    d.vkDestroyImage(gpu.device, texture.image, null);
    d.vkFreeMemory(gpu.device, texture.memory, null);
    texture.* = .{};
}

/// Makes some levels of an image ready for `to`, after all that was
/// done before.
pub fn barrier(gpu: *Gpu, image: vk.Image, aspect: vk.ImageAspectFlags, first: u32, levels: u32, from: vk.ImageLayout, to: vk.ImageLayout) void {
    const every = vk.VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT;
    const all = vk.VK_ACCESS_2_MEMORY_READ_BIT | vk.VK_ACCESS_2_MEMORY_WRITE_BIT;
    const change = [_]vk.ImageMemoryBarrier2{.{
        .src_stage_mask = every,
        .src_access_mask = vk.VK_ACCESS_2_MEMORY_WRITE_BIT,
        .dst_stage_mask = every,
        .dst_access_mask = all,
        .old_layout = from,
        .new_layout = to,
        .src_queue_family_index = vk.VK_QUEUE_FAMILY_IGNORED,
        .dst_queue_family_index = vk.VK_QUEUE_FAMILY_IGNORED,
        .image = image,
        .subresource_range = .{ .aspect_mask = aspect, .base_mip_level = first, .level_count = levels, .layer_count = 1 },
    }};
    gpu.d.vkCmdPipelineBarrier2(gpu.commands, &.{ .image_memory_barrier_count = 1, .p_image_memory_barriers = &change });
}

/// Prepares all of it for a use. What it held is lost if `fresh`.
pub fn become(texture: *Texture, gpu: *Gpu, layout: vk.ImageLayout, fresh: bool) void {
    barrier(gpu, texture.image, texture.aspect, 0, texture.levels, if (fresh) vk.VK_IMAGE_LAYOUT_UNDEFINED else texture.layout, layout);
    texture.layout = layout;
}

pub fn drawable(texture: *Texture, gpu: *Gpu) void {
    texture.become(gpu, if (texture.aspect == vk.VK_IMAGE_ASPECT_DEPTH_BIT) vk.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL else vk.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, true);
}

pub fn readable(texture: *Texture, gpu: *Gpu) void {
    texture.become(gpu, vk.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, false);
}

/// Fills the reduced copies from the first level and leaves all
/// readable.
pub fn reduce(texture: *Texture, gpu: *Gpu) void {
    const color = vk.VK_IMAGE_ASPECT_COLOR_BIT;
    const source = vk.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    const target = vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
    texture.become(gpu, target, false);
    for (1..texture.levels) |k| {
        const level: u32 = @intCast(k);
        barrier(gpu, texture.image, color, level - 1, 1, target, source);
        gpu.d.vkCmdBlitImage(gpu.commands, texture.image, source, texture.image, target, 1, &.{.{
            .src_subresource = .{ .aspect_mask = color, .mip_level = level - 1, .layer_count = 1 },
            .src_offsets = .{ .{}, texture.corner(level - 1) },
            .dst_subresource = .{ .aspect_mask = color, .mip_level = level, .layer_count = 1 },
            .dst_offsets = .{ .{}, texture.corner(level) },
        }}, vk.VK_FILTER_LINEAR);
    }
    const readable_layout = vk.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
    if (texture.levels > 1) barrier(gpu, texture.image, color, 0, texture.levels - 1, source, readable_layout);
    barrier(gpu, texture.image, color, texture.levels - 1, 1, target, readable_layout);
    texture.layout = readable_layout;
}

fn corner(texture: *const Texture, level: u32) vk.Offset3D {
    const shift: u5 = @intCast(level);
    return .{ .x = @intCast(@max(1, texture.width >> shift)), .y = @intCast(@max(1, texture.height >> shift)), .z = 1 };
}

fn whole(texture: *const Texture) [1]vk.BufferImageCopy {
    return .{.{
        .image_subresource = .{ .aspect_mask = texture.aspect, .layer_count = 1 },
        .image_extent = .{ .width = texture.width, .height = texture.height, .depth = 1 },
    }};
}

/// Bytes of the first level, four per pixel.
pub fn byteCount(texture: *const Texture) usize {
    return @as(usize, texture.width) * texture.height * 4;
}

pub fn copyFrom(texture: *Texture, gpu: *Gpu, buffer: *const Buffer) void {
    texture.become(gpu, vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, true);
    gpu.d.vkCmdCopyBufferToImage(gpu.commands, buffer.handle, texture.image, texture.layout, 1, &texture.whole());
    texture.readable(gpu);
}

/// Copies only this part of it; the rest stays.
pub const Part = struct { x: u32, y: u32, width: u32, height: u32 };

/// `buffer` is laid out for the whole picture.
pub fn copyPartsFrom(texture: *Texture, gpu: *Gpu, buffer: *const Buffer, parts: []const Part) void {
    texture.become(gpu, vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, false);
    for (parts) |part| {
        var copy = texture.whole();
        copy[0].buffer_offset = (@as(u64, part.y) * texture.width + part.x) * 4;
        copy[0].buffer_row_length = texture.width;
        copy[0].image_offset = .{ .x = @intCast(part.x), .y = @intCast(part.y) };
        copy[0].image_extent = .{ .width = part.width, .height = part.height, .depth = 1 };
        gpu.d.vkCmdCopyBufferToImage(gpu.commands, buffer.handle, texture.image, texture.layout, 1, &copy);
    }
    texture.readable(gpu);
}

pub fn copyTo(texture: *Texture, gpu: *Gpu, buffer: *const Buffer) void {
    texture.become(gpu, vk.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, false);
    gpu.d.vkCmdCopyImageToBuffer(gpu.commands, texture.image, texture.layout, buffer.handle, 1, &texture.whole());
}
