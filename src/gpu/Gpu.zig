//! The Vulkan device: one queue, one command buffer, one frame at a time.
const std = @import("std");
const vk = @import("vulkan");
const library = @import("library.zig");

const Gpu = @This();

/// `NoVulkan`: no suitable device or driver.
/// `GpuFailed`: a call failed that should not have.
pub const Error = error{ NoVulkan, GpuFailed, OutOfMemory };

const needed_version = vk.API_VERSION_1_3.toU32();
const max_devices = 16;
const max_families = 16;
/// Limit on all pictures that shaders read.
const max_sets = 64;
pub const forever = std.math.maxInt(u64);

instance: vk.Instance,
i: vk.InstanceWrapper,
physical: vk.PhysicalDevice,
name: [256]u8,
memory: vk.PhysicalDeviceMemoryProperties,
device: vk.Device,
d: vk.DeviceWrapper,
family: u32,
queue: vk.Queue,
pool: vk.CommandPool,
commands: vk.CommandBuffer,
fence: vk.Fence,
/// A frame is in progress, so the fence will be signaled.
busy: bool = false,
set_layout: vk.DescriptorSetLayout,
descriptor_pool: vk.DescriptorPool,
sampler: vk.Sampler,
/// For energies: 32 bits if they can be blended and filtered.
energy_format: vk.Format,

/// Says what Vulkan reported, since the caller only learns that it failed.
pub fn failed(err: anyerror) Error {
    std.log.err("Vulkan: {t}", .{err});
    return error.GpuFailed;
}

/// Passes on what a call returned.
pub fn check(result: anytype) Error!@typeInfo(@TypeOf(result)).error_union.payload {
    return result catch |err| failed(err);
}

/// `for_window` requests what showing pictures in a window needs.
pub fn init(for_window: bool) Error!Gpu {
    const find = library.load() orelse return error.NoVulkan;
    var gpu: Gpu = undefined;
    gpu.busy = false;
    const global: vk.BaseWrapper = .load(find);
    const app: vk.ApplicationInfo = .{ .p_application_name = "Phosphor", .application_version = 0, .engine_version = 0, .api_version = needed_version };
    const extensions = [_][*:0]const u8{ "VK_KHR_surface", "VK_KHR_win32_surface" };
    const info: vk.InstanceCreateInfo = .{
        .p_application_info = &app,
        .enabled_extension_count = if (for_window) extensions.len else 0,
        .pp_enabled_extension_names = &extensions,
    };
    gpu.instance = global.createInstance(&info, null) catch return error.NoVulkan;
    gpu.i = .load(gpu.instance, find);
    errdefer gpu.i.destroyInstance(gpu.instance, null);
    try gpu.choose();
    try gpu.open(for_window);
    errdefer gpu.d.destroyDevice(gpu.device, null);
    try gpu.prepare();
    return gpu;
}

/// Picks the device, preferring a graphics card to integrated graphics.
fn choose(gpu: *Gpu) Error!void {
    var devices: [max_devices]vk.PhysicalDevice = undefined;
    var count: u32 = max_devices;
    _ = try check(gpu.i.enumeratePhysicalDevices(gpu.instance, &count, &devices));
    var best: u32 = 0;
    for (devices[0..count]) |device| {
        const properties = gpu.i.getPhysicalDeviceProperties(device);
        const score: u32 = switch (properties.device_type) {
            .discrete_gpu => 4,
            .integrated_gpu => 3,
            .virtual_gpu => 2,
            else => 1,
        };
        if (properties.api_version < needed_version or score <= best or !gpu.hasFeatures(device)) continue;
        const family = gpu.graphicsFamily(device) orelse continue;
        best = score;
        gpu.physical = device;
        gpu.family = family;
        gpu.name = properties.device_name;
    }
    if (best == 0) return error.NoVulkan;
    gpu.memory = gpu.i.getPhysicalDeviceMemoryProperties(gpu.physical);
    const format_features = gpu.i.getPhysicalDeviceFormatProperties(gpu.physical, .r32_sfloat).optimal_tiling_features;
    gpu.energy_format = if (format_features.color_attachment_blend and format_features.sampled_image_filter_linear) .r32_sfloat else .r16_sfloat;
}

fn hasFeatures(gpu: *const Gpu, device: vk.PhysicalDevice) bool {
    var newer: vk.PhysicalDeviceVulkan13Features = .{};
    var features: vk.PhysicalDeviceFeatures2 = .{ .p_next = &newer, .features = .{} };
    gpu.i.getPhysicalDeviceFeatures2(device, &features);
    return newer.dynamic_rendering == .true and newer.synchronization_2 == .true;
}

fn graphicsFamily(gpu: *const Gpu, device: vk.PhysicalDevice) ?u32 {
    var families: [max_families]vk.QueueFamilyProperties = undefined;
    var count: u32 = max_families;
    gpu.i.getPhysicalDeviceQueueFamilyProperties(device, &count, &families);
    for (families[0..count], 0..) |family, index| {
        if (family.queue_flags.graphics) return @intCast(index);
    }
    return null;
}

fn open(gpu: *Gpu, for_window: bool) Error!void {
    const priority = [_]f32{1};
    const queues = [_]vk.DeviceQueueCreateInfo{.{ .queue_family_index = gpu.family, .queue_count = 1, .p_queue_priorities = &priority }};
    var features: vk.PhysicalDeviceVulkan13Features = .{ .dynamic_rendering = .true, .synchronization_2 = .true };
    const extensions = [_][*:0]const u8{"VK_KHR_swapchain"};
    const info: vk.DeviceCreateInfo = .{
        .p_next = &features,
        .queue_create_info_count = 1,
        .p_queue_create_infos = &queues,
        .enabled_extension_count = if (for_window) extensions.len else 0,
        .pp_enabled_extension_names = &extensions,
    };
    gpu.device = try check(gpu.i.createDevice(gpu.physical, &info, null));
    gpu.d = .load(gpu.device, gpu.i.dispatch.vkGetDeviceProcAddr orelse return error.NoVulkan);
    gpu.queue = gpu.d.getDeviceQueue(gpu.device, gpu.family, 0);
}

fn prepare(gpu: *Gpu) Error!void {
    const d = &gpu.d;
    gpu.pool = try check(d.createCommandPool(gpu.device, &.{ .queue_family_index = gpu.family }, null));
    const buffers: vk.CommandBufferAllocateInfo = .{ .command_pool = gpu.pool, .level = .primary, .command_buffer_count = 1 };
    try check(d.allocateCommandBuffers(gpu.device, &buffers, (&gpu.commands)[0..1]));
    gpu.fence = try check(d.createFence(gpu.device, &.{}, null));
    const binding = [_]vk.DescriptorSetLayoutBinding{.{
        .binding = 0,
        .descriptor_type = .combined_image_sampler,
        .descriptor_count = 1,
        .stage_flags = .{ .fragment = true },
    }};
    gpu.set_layout = try check(d.createDescriptorSetLayout(gpu.device, &.{ .binding_count = 1, .p_bindings = &binding }, null));
    const sizes = [_]vk.DescriptorPoolSize{.{ .type = .combined_image_sampler, .descriptor_count = max_sets }};
    gpu.descriptor_pool = try check(d.createDescriptorPool(gpu.device, &.{
        .flags = .{ .free_descriptor_set = true },
        .max_sets = max_sets,
        .pool_size_count = 1,
        .p_pool_sizes = &sizes,
    }, null));
    const edge = vk.SamplerAddressMode.clamp_to_edge;
    gpu.sampler = try check(d.createSampler(gpu.device, &.{
        .mag_filter = .linear,
        .min_filter = .linear,
        .mipmap_mode = .linear,
        .address_mode_u = edge,
        .address_mode_v = edge,
        .address_mode_w = edge,
        .mip_lod_bias = 0,
        .anisotropy_enable = .false,
        .max_anisotropy = 1,
        .compare_enable = .false,
        .compare_op = .never,
        .min_lod = 0,
        .max_lod = 16,
        .border_color = .float_transparent_black,
        .unnormalized_coordinates = .false,
    }, null));
}

/// Everything made with the device must be gone by now.
pub fn deinit(gpu: *Gpu) void {
    const d = &gpu.d;
    d.deviceWaitIdle(gpu.device) catch {};
    d.destroySampler(gpu.device, gpu.sampler, null);
    d.destroyDescriptorPool(gpu.device, gpu.descriptor_pool, null);
    d.destroyDescriptorSetLayout(gpu.device, gpu.set_layout, null);
    d.destroyFence(gpu.device, gpu.fence, null);
    d.destroyCommandPool(gpu.device, gpu.pool, null);
    d.destroyDevice(gpu.device, null);
    gpu.i.destroyInstance(gpu.instance, null);
}

/// The device name, for the user.
pub fn title(gpu: *const Gpu) []const u8 {
    return std.mem.sliceTo(&gpu.name, 0);
}

/// Waits for the frame in progress, if any.
pub fn wait(gpu: *Gpu) Error!void {
    if (!gpu.busy) return;
    _ = try check(gpu.d.waitForFences(gpu.device, &.{gpu.fence}, .true, forever));
    try check(gpu.d.resetFences(gpu.device, &.{gpu.fence}));
    gpu.busy = false;
}

/// Starts recording a frame, once the last one is done.
pub fn begin(gpu: *Gpu) Error!vk.CommandBuffer {
    try gpu.wait();
    try check(gpu.d.resetCommandPool(gpu.device, gpu.pool, .{}));
    try check(gpu.d.beginCommandBuffer(gpu.commands, &.{ .flags = .{ .one_time_submit = true } }));
    return gpu.commands;
}

/// Also, the most surfaces that can be drawn to at once.
pub const max_semaphores = 4;

/// Submits the frame. It starts after all of `after` and signals `then`, each
/// at most `max_semaphores`.
pub fn submit(gpu: *Gpu, after: []const vk.Semaphore, then: []const vk.Semaphore) Error!void {
    try check(gpu.d.endCommandBuffer(gpu.commands));
    const every: vk.PipelineStageFlags2 = .{ .all_commands = true };
    var waits: [max_semaphores]vk.SemaphoreSubmitInfo = undefined;
    var signals: [max_semaphores]vk.SemaphoreSubmitInfo = undefined;
    for (waits[0..after.len], after) |*to, it| to.* = .{ .semaphore = it, .value = 0, .stage_mask = every, .device_index = 0 };
    for (signals[0..then.len], then) |*to, it| to.* = .{ .semaphore = it, .value = 0, .stage_mask = every, .device_index = 0 };
    const buffers = [_]vk.CommandBufferSubmitInfo{.{ .command_buffer = gpu.commands, .device_mask = 0 }};
    const info = [_]vk.SubmitInfo2{.{
        .wait_semaphore_info_count = @intCast(after.len),
        .p_wait_semaphore_infos = &waits,
        .command_buffer_info_count = 1,
        .p_command_buffer_infos = &buffers,
        .signal_semaphore_info_count = @intCast(then.len),
        .p_signal_semaphore_infos = &signals,
    }};
    try check(gpu.d.queueSubmit2(gpu.queue, &info, gpu.fence));
    gpu.busy = true;
}

/// Memory with all of `flags`, and with `preferred` too if available.
pub fn allocate(gpu: *Gpu, requirements: vk.MemoryRequirements, flags: vk.MemoryPropertyFlags, preferred: vk.MemoryPropertyFlags) Error!vk.DeviceMemory {
    for ([_]vk.MemoryPropertyFlags{ flags.merge(preferred), flags }) |wanted| {
        for (gpu.memory.memory_types[0..gpu.memory.memory_type_count], 0..) |kind, index| {
            if (requirements.memory_type_bits & (@as(u32, 1) << @intCast(index)) == 0) continue;
            if (!kind.property_flags.contains(wanted)) continue;
            return gpu.d.allocateMemory(gpu.device, &.{ .allocation_size = requirements.size, .memory_type_index = @intCast(index) }, null) catch continue;
        }
    }
    return error.OutOfMemory;
}
