//! Finds the Vulkan library of the system at run time, so that Phosphor
//! starts without one.
const os = @import("../os.zig");
const vk = @import("vulkan");

/// Null if there is none. Never unloaded. Only Windows for now.
pub fn load() ?vk.PfnGetInstanceProcAddr {
    return @ptrCast(@alignCast(os.findSymbol("vulkan-1.dll", "vkGetInstanceProcAddr") orelse return null));
}
