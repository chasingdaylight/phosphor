//! Memory that both the processor and the GPU see.
const std = @import("std");
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");

const Buffer = @This();

pub const Use = enum { vertices, upload, download };

handle: vk.Buffer = .none,
memory: vk.DeviceMemory = .none,
bytes: []align(16) u8 = &.{},
use: Use,

/// Makes room for `size` bytes; what was there is lost if it grows.
/// The GPU must not be using the buffer.
pub fn reserve(buffer: *Buffer, gpu: *Gpu, size: usize) Gpu.Error!void {
    if (buffer.bytes.len >= size and size > 0) return;
    buffer.deinit(gpu);
    const d = &gpu.d;
    const room = @max(size + size / 2, 1 << 16);
    try Gpu.check(d.vkCreateBuffer(gpu.device, &.{ .size = room, .usage = switch (buffer.use) {
        .vertices => vk.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT,
        .upload => vk.VK_BUFFER_USAGE_TRANSFER_SRC_BIT,
        .download => vk.VK_BUFFER_USAGE_TRANSFER_DST_BIT,
    } }, null, &buffer.handle));
    errdefer buffer.deinit(gpu);
    var needs: vk.MemoryRequirements = .{};
    d.vkGetBufferMemoryRequirements(gpu.device, buffer.handle, &needs);
    const seen = vk.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | vk.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    // Reading uncached memory is very slow.
    const liked: vk.MemoryPropertyFlags = if (buffer.use == .download) vk.VK_MEMORY_PROPERTY_HOST_CACHED_BIT else vk.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT;
    buffer.memory = try gpu.allocate(needs, seen, liked);
    try Gpu.check(d.vkBindBufferMemory(gpu.device, buffer.handle, buffer.memory, 0));
    var start: ?*anyopaque = null;
    try Gpu.check(d.vkMapMemory(gpu.device, buffer.memory, 0, vk.VK_WHOLE_SIZE, 0, &start));
    const first: [*]align(16) u8 = @ptrCast(@alignCast(start orelse return error.GpuFailed));
    buffer.bytes = first[0..room];
}

pub fn deinit(buffer: *Buffer, gpu: *Gpu) void {
    gpu.d.vkDestroyBuffer(gpu.device, buffer.handle, null);
    gpu.d.vkFreeMemory(gpu.device, buffer.memory, null);
    buffer.* = .{ .use = buffer.use };
}

pub fn items(buffer: *Buffer, comptime T: type) []T {
    const count = buffer.bytes.len / @sizeOf(T);
    return @alignCast(std.mem.bytesAsSlice(T, buffer.bytes[0 .. count * @sizeOf(T)]));
}
