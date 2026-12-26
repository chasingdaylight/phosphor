//! Finds the system's Vulkan library at run time, so that Phosphor
//! starts without one.
const sysinfo = @import("builtin");

pub const Find = *const fn (instance: ?*anyopaque, name: [*:0]const u8) callconv(.c) ?*const anyopaque;

extern "kernel32" fn LoadLibraryA(name: [*:0]const u8) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GetProcAddress(library: *anyopaque, name: [*:0]const u8) callconv(.winapi) ?*const anyopaque;

/// Null if there is none. It is never unloaded. Only Windows for now.
pub fn load() ?Find {
    if (sysinfo.target.os.tag != .windows) return null;
    const library = LoadLibraryA("vulkan-1.dll") orelse return null;
    return @ptrCast(@alignCast(GetProcAddress(library, "vkGetInstanceProcAddr") orelse return null));
}
