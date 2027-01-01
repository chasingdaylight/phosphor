//! Finds the Vulkan library of the system at run time, so that Phosphor
//! starts without one.
const rstd = @import("rstd");
const vk = @import("vulkan");

/// Null if there is none. Never unloaded. Only Windows for now.
pub fn load() ?vk.PfnGetInstanceProcAddr {
    var library = rstd.dll.Dll.open("vulkan-1.dll") catch return null;
    return library.lookup(vk.PfnGetInstanceProcAddr, "vkGetInstanceProcAddr");
}
