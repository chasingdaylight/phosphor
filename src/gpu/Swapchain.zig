//! The pictures a window shows in turn.
const patience = @import("../constants/frames.zig").patience;
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");
const Texture = @import("Texture.zig");

const Swapchain = @This();

const max_images = 8;

surface: vk.SurfaceKHR,
chain: vk.SwapchainKHR = .none,
images: [max_images]vk.Image = undefined,
views: [max_images]vk.ImageView = @splat(.none),
/// Signaled when a picture is drawn, one for each.
drawn: [max_images]vk.Semaphore = @splat(.none),
/// Signaled when the picture handed out may be drawn to.
free: vk.Semaphore = .none,
count: u32 = 0,
width: u32 = 0,
height: u32 = 0,
/// No longer fits the window.
stale: bool = false,

/// `window` and `instance` are the system's handles.
pub fn init(gpu: *Gpu, instance: ?*anyopaque, window: ?*anyopaque) Gpu.Error!Swapchain {
    const create = gpu.surfaces.vkCreateWin32SurfaceKHR orelse return error.NoVulkan;
    const supports = gpu.surfaces.vkGetPhysicalDeviceSurfaceSupportKHR orelse return error.NoVulkan;
    var chain: Swapchain = .{ .surface = .none };
    try Gpu.check(create(gpu.instance, &.{ .hinstance = instance, .hwnd = window }, null, &chain.surface));
    errdefer chain.deinit(gpu);
    var supported: vk.Bool32 = 0;
    try Gpu.check(supports(gpu.physical, gpu.family, chain.surface, &supported));
    if (supported == 0 or !try chain.hasFormat(gpu)) return error.NoVulkan;
    try Gpu.check(gpu.d.vkCreateSemaphore(gpu.device, &.{}, null, &chain.free));
    return chain;
}

fn hasFormat(chain: *const Swapchain, gpu: *Gpu) Gpu.Error!bool {
    const get = gpu.surfaces.vkGetPhysicalDeviceSurfaceFormatsKHR orelse return false;
    var formats: [64]vk.SurfaceFormatKHR = undefined;
    var count: u32 = formats.len;
    try Gpu.check(get(gpu.physical, chain.surface, &count, &formats));
    for (formats[0..count]) |format| {
        if (format.format == Texture.color_format and format.color_space == vk.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) return true;
    }
    return false;
}

pub fn deinit(chain: *Swapchain, gpu: *Gpu) void {
    _ = gpu.d.vkDeviceWaitIdle(gpu.device);
    chain.drop(gpu);
    gpu.d.vkDestroySemaphore(gpu.device, chain.free, null);
    if (gpu.swapchains.vkDestroySwapchainKHR) |destroy| destroy(gpu.device, chain.chain, null);
    if (gpu.surfaces.vkDestroySurfaceKHR) |destroy| destroy(gpu.instance, chain.surface, null);
}

fn drop(chain: *Swapchain, gpu: *Gpu) void {
    for (chain.views[0..chain.count], chain.drawn[0..chain.count]) |*view, *semaphore| {
        gpu.d.vkDestroyImageView(gpu.device, view.*, null);
        gpu.d.vkDestroySemaphore(gpu.device, semaphore.*, null);
        view.* = .none;
        semaphore.* = .none;
    }
    chain.count = 0;
}

fn fit(chain: *Swapchain, gpu: *Gpu, width: u32, height: u32) Gpu.Error!bool {
    const ask = gpu.surfaces.vkGetPhysicalDeviceSurfaceCapabilitiesKHR orelse return error.NoVulkan;
    const create = gpu.swapchains.vkCreateSwapchainKHR orelse return error.NoVulkan;
    const list = gpu.swapchains.vkGetSwapchainImagesKHR orelse return error.NoVulkan;
    const destroy = gpu.swapchains.vkDestroySwapchainKHR orelse return error.NoVulkan;
    try Gpu.check(gpu.d.vkDeviceWaitIdle(gpu.device));
    var able: vk.SurfaceCapabilitiesKHR = .{};
    try Gpu.check(ask(gpu.physical, chain.surface, &able));
    // While a window changes its size the two may differ.
    if (able.current_extent.width != width or able.current_extent.height != height) return false;
    chain.drop(gpu);
    const old = chain.chain;
    const wanted = @max(able.min_image_count, 3);
    const most = if (able.max_image_count == 0) max_images else @min(able.max_image_count, max_images);
    try Gpu.check(create(gpu.device, &.{
        .surface = chain.surface,
        .min_image_count = @min(wanted, most),
        .image_format = Texture.color_format,
        .image_color_space = vk.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR,
        .image_extent = able.current_extent,
        .image_array_layers = 1,
        .image_usage = vk.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT,
        .pre_transform = able.current_transform,
        .composite_alpha = vk.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
        // Waits for the screen, never drops or tears.
        .present_mode = vk.VK_PRESENT_MODE_FIFO_KHR,
        .clipped = 1,
        .old_swapchain = old,
    }, null, &chain.chain));
    destroy(gpu.device, old, null);
    var count: u32 = max_images;
    try Gpu.check(list(gpu.device, chain.chain, &count, &chain.images));
    for (0..count) |i| {
        chain.count = @intCast(i + 1);
        chain.views[i] = try Texture.viewOf(gpu, chain.images[i], Texture.color_format, vk.VK_IMAGE_ASPECT_COLOR_BIT, 1);
        try Gpu.check(gpu.d.vkCreateSemaphore(gpu.device, &.{}, null, &chain.drawn[i]));
    }
    chain.width = width;
    chain.height = height;
    chain.stale = false;
    return true;
}

/// The next picture to draw to, for a window of that size; null if
/// there is none now. The last frame must be done.
pub fn next(chain: *Swapchain, gpu: *Gpu, width: u32, height: u32) Gpu.Error!?u32 {
    const acquire = gpu.swapchains.vkAcquireNextImageKHR orelse return error.NoVulkan;
    if (chain.stale or chain.count == 0 or chain.width != width or chain.height != height) {
        if (!try chain.fit(gpu, width, height)) return null;
    }
    var index: u32 = 0;
    const result = acquire(gpu.device, chain.chain, patience, chain.free, .none, &index);
    if (result == vk.VK_ERROR_OUT_OF_DATE_KHR) {
        chain.stale = true;
        return null;
    }
    try Gpu.check(result);
    // The other good ones are that there is none yet.
    if (result != 0 and result != vk.VK_SUBOPTIMAL_KHR) return null;
    return index;
}

/// Shows a picture once its drawing is done.
pub fn show(chain: *Swapchain, gpu: *Gpu, index: u32) Gpu.Error!void {
    const present = gpu.swapchains.vkQueuePresentKHR orelse return error.NoVulkan;
    const result = present(gpu.queue, &.{
        .wait_semaphore_count = 1,
        .p_wait_semaphores = &.{chain.drawn[index]},
        .swapchain_count = 1,
        .p_swapchains = &.{chain.chain},
        .p_image_indices = &.{index},
    });
    if (result == vk.VK_ERROR_OUT_OF_DATE_KHR or result == vk.VK_SUBOPTIMAL_KHR) {
        chain.stale = true;
    } else try Gpu.check(result);
}
