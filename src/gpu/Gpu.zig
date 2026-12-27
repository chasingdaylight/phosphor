//! The Vulkan device: one queue, one command buffer, one frame at a time.
const std = @import("std");
const vk = @import("vk.zig");
const library = @import("library.zig");

const Gpu = @This();

/// `NoVulkan`: no suitable device or driver.
/// `GpuFailed`: a call failed that should not have.
pub const Error = error{ NoVulkan, GpuFailed, OutOfMemory };

const needed_version = (1 << 22) | (3 << 12);
const max_devices = 16;
const max_families = 16;
/// Limit on all pictures that shaders read.
const max_sets = 64;
pub const forever = std.math.maxInt(u64);

find: library.Find,
instance: vk.Instance,
i: vk.InstanceCalls,
surfaces: vk.SurfaceCalls,
physical: vk.PhysicalDevice,
name: [256]u8,
memory: vk.PhysicalDeviceMemoryProperties,
device: vk.Device,
d: vk.DeviceCalls,
swapchains: vk.SwapchainCalls,
family: u32,
queue: vk.Queue,
pool: vk.CommandPool,
commands: vk.CommandBuffer,
fence: vk.Fence,
/// A frame is in progress, so the fence will be signaled.
busy: bool = false,
set_layout: vk.DescriptorSetLayout,
sets: vk.DescriptorPool,
sampler: vk.Sampler,
/// For energies: 32 bits if they can be blended and filtered.
energy_format: vk.Format,

pub fn check(result: vk.Result) Error!void {
    if (result < 0) return error.GpuFailed;
}

/// Fills a table of functions; a missing one is an error unless optional.
fn load(comptime Calls: type, find: anytype, from: anytype) Error!Calls {
    var calls: Calls = undefined;
    inline for (@typeInfo(Calls).@"struct".field_names) |name| {
        const found = find(from, name);
        const Field = @FieldType(Calls, name);
        @field(calls, name) = if (@typeInfo(Field) == .optional)
            @ptrCast(@alignCast(found))
        else
            @ptrCast(@alignCast(found orelse return error.NoVulkan));
    }
    return calls;
}

/// `for_window` requests what showing pictures in a window needs.
pub fn init(for_window: bool) Error!Gpu {
    const find = library.load() orelse return error.NoVulkan;
    var gpu: Gpu = undefined;
    gpu.find = find;
    gpu.busy = false;
    const global = try load(vk.GlobalCalls, find, null);
    const app: vk.ApplicationInfo = .{ .p_application_name = "Phosphor", .api_version = needed_version };
    const extensions = [_][*:0]const u8{ "VK_KHR_surface", "VK_KHR_win32_surface" };
    const info: vk.InstanceCreateInfo = .{
        .p_application_info = &app,
        .enabled_extension_count = if (for_window) extensions.len else 0,
        .pp_enabled_extension_names = &extensions,
    };
    if (global.vkCreateInstance(&info, null, &gpu.instance) < 0) return error.NoVulkan;
    gpu.i = try load(vk.InstanceCalls, find, gpu.instance);
    errdefer gpu.i.vkDestroyInstance(gpu.instance, null);
    gpu.surfaces = try load(vk.SurfaceCalls, find, gpu.instance);
    try gpu.choose();
    try gpu.open(for_window);
    errdefer gpu.d.vkDestroyDevice(gpu.device, null);
    try gpu.prepare();
    return gpu;
}

/// Picks the device, preferring a graphics card to integrated graphics.
fn choose(gpu: *Gpu) Error!void {
    var devices: [max_devices]vk.PhysicalDevice = undefined;
    var count: u32 = max_devices;
    try check(gpu.i.vkEnumeratePhysicalDevices(gpu.instance, &count, &devices));
    var best: u32 = 0;
    for (devices[0..count]) |device| {
        var properties: vk.PhysicalDeviceProperties = undefined;
        gpu.i.vkGetPhysicalDeviceProperties(device, &properties);
        const worth: u32 = switch (properties.device_type) {
            vk.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU => 4,
            vk.VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU => 3,
            vk.VK_PHYSICAL_DEVICE_TYPE_VIRTUAL_GPU => 2,
            else => 1,
        };
        if (properties.api_version < needed_version or worth <= best or !gpu.hasFeatures(device)) continue;
        const family = gpu.graphicsFamily(device) orelse continue;
        best = worth;
        gpu.physical = device;
        gpu.family = family;
        gpu.name = properties.device_name;
    }
    if (best == 0) return error.NoVulkan;
    gpu.i.vkGetPhysicalDeviceMemoryProperties(gpu.physical, &gpu.memory);
    var format: vk.FormatProperties = .{};
    gpu.i.vkGetPhysicalDeviceFormatProperties(gpu.physical, vk.VK_FORMAT_R32_SFLOAT, &format);
    const wanted = vk.VK_FORMAT_FEATURE_COLOR_ATTACHMENT_BLEND_BIT | vk.VK_FORMAT_FEATURE_SAMPLED_IMAGE_FILTER_LINEAR_BIT;
    gpu.energy_format = if (format.optimal_tiling_features & wanted == wanted) vk.VK_FORMAT_R32_SFLOAT else vk.VK_FORMAT_R16_SFLOAT;
}

fn hasFeatures(gpu: *const Gpu, device: vk.PhysicalDevice) bool {
    var newer: vk.PhysicalDeviceVulkan13Features = .{};
    var features: vk.PhysicalDeviceFeatures2 = .{ .p_next = &newer };
    gpu.i.vkGetPhysicalDeviceFeatures2(device, &features);
    return newer.dynamic_rendering != 0 and newer.synchronization2 != 0;
}

fn graphicsFamily(gpu: *const Gpu, device: vk.PhysicalDevice) ?u32 {
    var families: [max_families]vk.QueueFamilyProperties = undefined;
    var count: u32 = max_families;
    gpu.i.vkGetPhysicalDeviceQueueFamilyProperties(device, &count, &families);
    for (families[0..count], 0..) |family, index| {
        if (family.queue_flags & vk.VK_QUEUE_GRAPHICS_BIT != 0) return @intCast(index);
    }
    return null;
}

fn open(gpu: *Gpu, for_window: bool) Error!void {
    const priority = [_]f32{1};
    const queues = [_]vk.DeviceQueueCreateInfo{.{ .queue_family_index = gpu.family, .queue_count = 1, .p_queue_priorities = &priority }};
    var features: vk.PhysicalDeviceVulkan13Features = .{ .dynamic_rendering = 1, .synchronization2 = 1 };
    const extensions = [_][*:0]const u8{"VK_KHR_swapchain"};
    const info: vk.DeviceCreateInfo = .{
        .p_next = &features,
        .queue_create_info_count = 1,
        .p_queue_create_infos = &queues,
        .enabled_extension_count = if (for_window) extensions.len else 0,
        .pp_enabled_extension_names = &extensions,
    };
    try check(gpu.i.vkCreateDevice(gpu.physical, &info, null, &gpu.device));
    gpu.d = try load(vk.DeviceCalls, gpu.i.vkGetDeviceProcAddr, gpu.device);
    gpu.swapchains = try load(vk.SwapchainCalls, gpu.i.vkGetDeviceProcAddr, gpu.device);
    gpu.d.vkGetDeviceQueue(gpu.device, gpu.family, 0, &gpu.queue);
}

fn prepare(gpu: *Gpu) Error!void {
    const d = &gpu.d;
    try check(d.vkCreateCommandPool(gpu.device, &.{ .queue_family_index = gpu.family }, null, &gpu.pool));
    const buffers: vk.CommandBufferAllocateInfo = .{ .command_pool = gpu.pool, .level = vk.VK_COMMAND_BUFFER_LEVEL_PRIMARY, .command_buffer_count = 1 };
    try check(d.vkAllocateCommandBuffers(gpu.device, &buffers, (&gpu.commands)[0..1]));
    try check(d.vkCreateFence(gpu.device, &.{}, null, &gpu.fence));
    const binding = [_]vk.DescriptorSetLayoutBinding{.{
        .binding = 0,
        .descriptor_type = vk.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
        .descriptor_count = 1,
        .stage_flags = vk.VK_SHADER_STAGE_FRAGMENT_BIT,
    }};
    try check(d.vkCreateDescriptorSetLayout(gpu.device, &.{ .binding_count = 1, .p_bindings = &binding }, null, &gpu.set_layout));
    const sizes = [_]vk.DescriptorPoolSize{.{ .type = vk.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptor_count = max_sets }};
    try check(d.vkCreateDescriptorPool(gpu.device, &.{
        .flags = vk.VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT,
        .max_sets = max_sets,
        .pool_size_count = 1,
        .p_pool_sizes = &sizes,
    }, null, &gpu.sets));
    const edge = vk.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
    try check(d.vkCreateSampler(gpu.device, &.{
        .mag_filter = vk.VK_FILTER_LINEAR,
        .min_filter = vk.VK_FILTER_LINEAR,
        .mipmap_mode = vk.VK_SAMPLER_MIPMAP_MODE_LINEAR,
        .address_mode_u = edge,
        .address_mode_v = edge,
        .address_mode_w = edge,
        .max_lod = 16,
    }, null, &gpu.sampler));
}

/// Everything made with the device must be gone by now.
pub fn deinit(gpu: *Gpu) void {
    const d = &gpu.d;
    _ = d.vkDeviceWaitIdle(gpu.device);
    d.vkDestroySampler(gpu.device, gpu.sampler, null);
    d.vkDestroyDescriptorPool(gpu.device, gpu.sets, null);
    d.vkDestroyDescriptorSetLayout(gpu.device, gpu.set_layout, null);
    d.vkDestroyFence(gpu.device, gpu.fence, null);
    d.vkDestroyCommandPool(gpu.device, gpu.pool, null);
    d.vkDestroyDevice(gpu.device, null);
    gpu.i.vkDestroyInstance(gpu.instance, null);
}

/// The device name, for the user.
pub fn title(gpu: *const Gpu) []const u8 {
    return std.mem.sliceTo(&gpu.name, 0);
}

/// Waits for the frame in progress, if any.
pub fn wait(gpu: *Gpu) Error!void {
    if (!gpu.busy) return;
    try check(gpu.d.vkWaitForFences(gpu.device, 1, &.{gpu.fence}, 1, forever));
    try check(gpu.d.vkResetFences(gpu.device, 1, &.{gpu.fence}));
    gpu.busy = false;
}

/// Starts recording a frame, once the last one is done.
pub fn begin(gpu: *Gpu) Error!vk.CommandBuffer {
    try gpu.wait();
    try check(gpu.d.vkResetCommandPool(gpu.device, gpu.pool, 0));
    try check(gpu.d.vkBeginCommandBuffer(gpu.commands, &.{ .flags = vk.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }));
    return gpu.commands;
}

/// Also, the most surfaces that can be drawn to at once.
pub const most_semaphores = 2;

/// Submits the frame. It starts after all of `after` and signals `then`, each
/// at most `most_semaphores`.
pub fn submit(gpu: *Gpu, after: []const vk.Semaphore, then: []const vk.Semaphore) Error!void {
    try check(gpu.d.vkEndCommandBuffer(gpu.commands));
    const every = vk.VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT;
    var waits: [most_semaphores]vk.SemaphoreSubmitInfo = undefined;
    var signals: [most_semaphores]vk.SemaphoreSubmitInfo = undefined;
    for (waits[0..after.len], after) |*to, it| to.* = .{ .semaphore = it, .stage_mask = every };
    for (signals[0..then.len], then) |*to, it| to.* = .{ .semaphore = it, .stage_mask = every };
    const buffers = [_]vk.CommandBufferSubmitInfo{.{ .command_buffer = gpu.commands }};
    const info = [_]vk.SubmitInfo2{.{
        .wait_semaphore_info_count = @intCast(after.len),
        .p_wait_semaphore_infos = &waits,
        .command_buffer_info_count = 1,
        .p_command_buffer_infos = &buffers,
        .signal_semaphore_info_count = @intCast(then.len),
        .p_signal_semaphore_infos = &signals,
    }};
    try check(gpu.d.vkQueueSubmit2(gpu.queue, 1, &info, gpu.fence));
    gpu.busy = true;
}

/// Memory with all of `flags`, and with `liked` too if available.
pub fn allocate(gpu: *Gpu, needs: vk.MemoryRequirements, flags: vk.MemoryPropertyFlags, liked: vk.MemoryPropertyFlags) Error!vk.DeviceMemory {
    for ([_]vk.MemoryPropertyFlags{ flags | liked, flags }) |wanted| {
        for (gpu.memory.memory_types[0..gpu.memory.memory_type_count], 0..) |kind, index| {
            if (needs.memory_type_bits & (@as(u32, 1) << @intCast(index)) == 0) continue;
            if (kind.property_flags & wanted != wanted) continue;
            var memory: vk.DeviceMemory = .none;
            const result = gpu.d.vkAllocateMemory(gpu.device, &.{ .allocation_size = needs.size, .memory_type_index = @intCast(index) }, null, &memory);
            if (result >= 0) return memory;
        }
    }
    return error.OutOfMemory;
}
