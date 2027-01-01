//! Memory visible to both the processor and the GPU.
const std = @import("std");
const vk = @import("vulkan");
const Gpu = @import("Gpu.zig");

const Buffer = @This();

pub const Use = enum { vertices, upload, download };

handle: vk.Buffer = .null,
memory: vk.DeviceMemory = .null,
bytes: []align(16) u8 = &.{},
use: Use,

/// Makes room for `size` bytes; growing loses the contents. The GPU must not
/// be using the buffer.
pub fn reserve(buffer: *Buffer, gpu: *Gpu, size: usize) Gpu.Error!void {
    if (buffer.bytes.len >= size and size > 0) return;
    buffer.deinit(gpu);
    const d = &gpu.d;
    const capacity = @max(size + size / 2, 1 << 16);
    buffer.handle = try Gpu.check(d.createBuffer(gpu.device, &.{ .size = capacity, .sharing_mode = .exclusive, .usage = switch (buffer.use) {
        .vertices => .{ .vertex_buffer = true },
        .upload => .{ .transfer_src = true },
        .download => .{ .transfer_dst = true },
    } }, null));
    errdefer buffer.deinit(gpu);
    const requirements = d.getBufferMemoryRequirements(gpu.device, buffer.handle);
    const required: vk.MemoryPropertyFlags = .{ .host_visible = true, .host_coherent = true };
    // Reading uncached memory is very slow.
    const preferred: vk.MemoryPropertyFlags = if (buffer.use == .download) .{ .host_cached = true } else .{ .device_local = true };
    buffer.memory = try gpu.allocate(requirements, required, preferred);
    try Gpu.check(d.bindBufferMemory(gpu.device, buffer.handle, buffer.memory, 0));
    const start = try Gpu.check(d.mapMemory(gpu.device, buffer.memory, 0, vk.WHOLE_SIZE, .{}));
    const first: [*]align(16) u8 = @ptrCast(@alignCast(start orelse return error.GpuFailed));
    buffer.bytes = first[0..capacity];
}

pub fn deinit(buffer: *Buffer, gpu: *Gpu) void {
    gpu.d.destroyBuffer(gpu.device, buffer.handle, null);
    gpu.d.freeMemory(gpu.device, buffer.memory, null);
    buffer.* = .{ .use = buffer.use };
}

pub fn items(buffer: *Buffer, comptime T: type) []T {
    const count = buffer.bytes.len / @sizeOf(T);
    return @alignCast(std.mem.bytesAsSlice(T, buffer.bytes[0 .. count * @sizeOf(T)]));
}
