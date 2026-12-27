//! Finds the system's Vulkan library at run time, so that Phosphor
//! starts without one.
const os = @import("../os.zig");

pub const Find = *const fn (instance: ?*anyopaque, name: [*:0]const u8) callconv(.c) ?*const anyopaque;

/// Null if there is none. It is never unloaded. Only Windows for now.
pub fn load() ?Find {
    return @ptrCast(@alignCast(os.findSymbol("vulkan-1.dll", "vkGetInstanceProcAddr") orelse return null));
}
