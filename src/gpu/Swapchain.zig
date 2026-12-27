//! The pictures a window shows in turn.
const patience = @import("../constants/frames.zig").patience;
const vk = @import("vulkan");
const Gpu = @import("Gpu.zig");
const Texture = @import("Texture.zig");

const Swapchain = @This();

const max_images = 8;

surface: vk.SurfaceKHR,
chain: vk.SwapchainKHR = .null,
images: [max_images]vk.Image = undefined,
views: [max_images]vk.ImageView = @splat(.null),
/// One per picture, signaled when it is drawn.
drawn: [max_images]vk.Semaphore = @splat(.null),
/// Signaled when the acquired picture may be drawn to.
free: vk.Semaphore = .null,
count: u32 = 0,
width: u32 = 0,
height: u32 = 0,
/// No longer fits the window.
stale: bool = false,
filled: Filled,

/// How its pictures are made: drawn, or copied from a buffer.
pub const Filled = enum { drawings, copies };

/// `window` and `instance` are system handles.
pub fn init(gpu: *Gpu, instance: ?*anyopaque, window: ?*anyopaque, filled: Filled) Gpu.Error!Swapchain {
    var chain: Swapchain = .{ .surface = .null, .filled = filled };
    chain.surface = try Gpu.check(gpu.i.createWin32SurfaceKHR(gpu.instance, &.{
        .hinstance = @ptrCast(instance orelse return error.NoVulkan),
        .hwnd = @ptrCast(window orelse return error.NoVulkan),
    }, null));
    errdefer chain.deinit(gpu);
    const supported = try Gpu.check(gpu.i.getPhysicalDeviceSurfaceSupportKHR(gpu.physical, gpu.family, chain.surface));
    if (supported == .false or !try chain.hasFormat(gpu)) return error.NoVulkan;
    chain.free = try Gpu.check(gpu.d.createSemaphore(gpu.device, &.{}, null));
    return chain;
}

/// Neither tears. The show waits for the screen, so that no picture of it is
/// dropped; copies are dropped for a newer one if possible, so that none waits.
fn mode(chain: *const Swapchain, gpu: *Gpu) Gpu.Error!vk.PresentModeKHR {
    if (chain.filled == .drawings) return .fifo_khr;
    var modes: [16]vk.PresentModeKHR = undefined;
    var count: u32 = modes.len;
    _ = try Gpu.check(gpu.i.getPhysicalDeviceSurfacePresentModesKHR(gpu.physical, chain.surface, &count, &modes));
    for (modes[0..count]) |it| if (it == .mailbox_khr) return it;
    return .fifo_khr;
}

fn hasFormat(chain: *const Swapchain, gpu: *Gpu) Gpu.Error!bool {
    var formats: [64]vk.SurfaceFormatKHR = undefined;
    var count: u32 = formats.len;
    _ = try Gpu.check(gpu.i.getPhysicalDeviceSurfaceFormatsKHR(gpu.physical, chain.surface, &count, &formats));
    for (formats[0..count]) |format| {
        if (format.format == Texture.color_format and format.color_space == .srgb_nonlinear_khr) return true;
    }
    return false;
}

pub fn deinit(chain: *Swapchain, gpu: *Gpu) void {
    gpu.d.deviceWaitIdle(gpu.device) catch {};
    chain.drop(gpu);
    gpu.d.destroySemaphore(gpu.device, chain.free, null);
    gpu.d.destroySwapchainKHR(gpu.device, chain.chain, null);
    gpu.i.destroySurfaceKHR(gpu.instance, chain.surface, null);
}

fn drop(chain: *Swapchain, gpu: *Gpu) void {
    for (chain.views[0..chain.count], chain.drawn[0..chain.count]) |*view, *semaphore| {
        gpu.d.destroyImageView(gpu.device, view.*, null);
        gpu.d.destroySemaphore(gpu.device, semaphore.*, null);
        view.* = .null;
        semaphore.* = .null;
    }
    chain.count = 0;
}

fn fit(chain: *Swapchain, gpu: *Gpu, width: u32, height: u32) Gpu.Error!bool {
    try Gpu.check(gpu.d.deviceWaitIdle(gpu.device));
    const able = try Gpu.check(gpu.i.getPhysicalDeviceSurfaceCapabilitiesKHR(gpu.physical, chain.surface));
    // The two may differ while a window is being resized.
    if (able.current_extent.width != width or able.current_extent.height != height) return false;
    const usage: vk.ImageUsageFlags = switch (chain.filled) {
        .drawings => .{ .color_attachment = true },
        // Needed too, since the pictures get views.
        .copies => .{ .color_attachment = true, .transfer_dst = true },
    };
    if (!able.supported_usage_flags.contains(usage)) return error.NoVulkan;
    chain.drop(gpu);
    const old = chain.chain;
    const wanted = @max(able.min_image_count, 3);
    const most = if (able.max_image_count == 0) max_images else @min(able.max_image_count, max_images);
    chain.chain = try Gpu.check(gpu.d.createSwapchainKHR(gpu.device, &.{
        .surface = chain.surface,
        .min_image_count = @min(wanted, most),
        .image_format = Texture.color_format,
        .image_color_space = .srgb_nonlinear_khr,
        .image_extent = able.current_extent,
        .image_array_layers = 1,
        .image_usage = usage,
        .image_sharing_mode = .exclusive,
        .pre_transform = able.current_transform,
        .composite_alpha = .{ .opaque_khr = true },
        .present_mode = try chain.mode(gpu),
        .clipped = .true,
        .old_swapchain = old,
    }, null));
    gpu.d.destroySwapchainKHR(gpu.device, old, null);
    var count: u32 = max_images;
    _ = try Gpu.check(gpu.d.getSwapchainImagesKHR(gpu.device, chain.chain, &count, &chain.images));
    for (0..count) |i| {
        chain.count = @intCast(i + 1);
        chain.views[i] = try Texture.viewOf(gpu, chain.images[i], Texture.color_format, .{ .color = true }, 1);
        chain.drawn[i] = try Gpu.check(gpu.d.createSemaphore(gpu.device, &.{}, null));
    }
    chain.width = width;
    chain.height = height;
    chain.stale = false;
    return true;
}

/// The next picture to draw to, for a window of that size; null if none is
/// available now. The last frame must be done.
pub fn next(chain: *Swapchain, gpu: *Gpu, width: u32, height: u32) Gpu.Error!?u32 {
    if (chain.stale or chain.count == 0 or chain.width != width or chain.height != height) {
        if (!try chain.fit(gpu, width, height)) return null;
    }
    const got = gpu.d.acquireNextImageKHR(gpu.device, chain.chain, patience, chain.free, .null) catch |err| switch (err) {
        error.OutOfDateKHR => {
            chain.stale = true;
            return null;
        },
        else => return Gpu.failed(err),
    };
    // The other success codes mean that no picture is ready.
    return if (got.result == .success or got.result == .suboptimal_khr) got.image_index else null;
}

/// Shows a picture once its drawing is done.
pub fn show(chain: *Swapchain, gpu: *Gpu, index: u32) Gpu.Error!void {
    const result = gpu.d.queuePresentKHR(gpu.queue, &.{
        .wait_semaphore_count = 1,
        .p_wait_semaphores = &.{chain.drawn[index]},
        .swapchain_count = 1,
        .p_swapchains = &.{chain.chain},
        .p_image_indices = &.{index},
    }) catch |err| switch (err) {
        error.OutOfDateKHR => .suboptimal_khr,
        else => return Gpu.failed(err),
    };
    if (result == .suboptimal_khr) chain.stale = true;
}
