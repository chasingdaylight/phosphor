//! What Phosphor asks of the operating system beyond `std`, the window
//! apart (`gui/win32/constants.zig`). Only Windows for now.
const std = @import("std");
const sysinfo = @import("builtin");

const windows = sysinfo.target.os.tag == .windows;

/// Loads a library of the system and finds `symbol` in it; null if either
/// is missing. The library is never unloaded.
pub fn findSymbol(library: [*:0]const u8, symbol: [*:0]const u8) ?*const anyopaque {
    if (!windows) return null;
    return win32.GetProcAddress(win32.LoadLibraryA(library) orelse return null, symbol);
}

/// How far local time is ahead of Universal Time now, summer time
/// included, in seconds; 0 where it is not known.
pub fn localTimeOffset() f64 {
    if (!windows) return 0;
    var zone: win32.Zone = undefined;
    const kind = win32.GetTimeZoneInformation(&zone);
    if (kind == win32.zone_invalid) return 0;
    const extra = if (kind == win32.zone_daylight) zone.daylight_bias else zone.standard_bias;
    return -@as(f64, @floatFromInt(zone.bias + extra)) * std.time.s_per_min;
}

const win32 = struct {
    const SystemTime = extern struct { parts: [8]u16 };
    const Zone = extern struct {
        /// Minutes that local time is behind Universal Time.
        bias: i32,
        standard_name: [32]u16,
        standard_date: SystemTime,
        standard_bias: i32,
        daylight_name: [32]u16,
        daylight_date: SystemTime,
        daylight_bias: i32,
    };
    const zone_daylight = 2;
    const zone_invalid = std.math.maxInt(u32);

    extern "kernel32" fn GetTimeZoneInformation(zone: *Zone) callconv(.winapi) u32;
    extern "kernel32" fn LoadLibraryA(name: [*:0]const u8) callconv(.winapi) ?*anyopaque;
    extern "kernel32" fn GetProcAddress(library: *anyopaque, name: [*:0]const u8) callconv(.winapi) ?*const anyopaque;
};
