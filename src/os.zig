//! What Phosphor asks of the operating system beyond `std`, the window
//! apart (`gui/win32/constants.zig`). Only Windows for now.
const std = @import("std");
const sysinfo = @import("builtin");
const count = @import("constants/windows_time.zig");

const windows = sysinfo.target.os.tag == .windows;

/// Loads a library of the system and finds `symbol` in it; null if either
/// is missing. The library is never unloaded.
pub fn findSymbol(library: [*:0]const u8, symbol: [*:0]const u8) ?*const anyopaque {
    if (!windows) return null;
    return win32.GetProcAddress(win32.LoadLibraryA(library) orelse return null, symbol);
}

/// How far this computer's local time is ahead of Universal Time, in
/// seconds, at a time in seconds from the beginning of 1970, by the rules
/// for summer time of that year as far as the system knows them; 0 where it
/// is not known.
pub fn localTimeOffsetAt(seconds: f64) f64 {
    if (!windows) return 0;
    const ticks = (seconds + count.seconds_to_1970) * count.ticks_per_second;
    if (!(ticks > count.first_ticks and ticks < count.last_ticks)) return standardOffset();
    const universal: u64 = @intFromFloat(ticks);
    var utc: win32.SystemTime = undefined;
    var local: win32.SystemTime = undefined;
    var there: u64 = 0;
    if (win32.FileTimeToSystemTime(&universal, &utc) == 0) return standardOffset();
    if (win32.SystemTimeToTzSpecificLocalTimeEx(null, &utc, &local) == 0) return standardOffset();
    if (win32.SystemTimeToFileTime(&local, &there) == 0) return standardOffset();
    // Both are in whole milliseconds, or `there` is.
    const way = (@as(f64, @floatFromInt(there)) - ticks) / count.ticks_per_second;
    return @round(way / std.time.s_per_min) * std.time.s_per_min;
}

fn standardOffset() f64 {
    var zone: win32.Zone = undefined;
    if (win32.GetTimeZoneInformation(&zone) == win32.zone_invalid) return 0;
    return -@as(f64, @floatFromInt(zone.bias + zone.standard_bias)) * std.time.s_per_min;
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
    const zone_invalid = std.math.maxInt(u32);

    extern "kernel32" fn FileTimeToSystemTime(ticks: *const u64, time: *SystemTime) callconv(.winapi) i32;
    extern "kernel32" fn SystemTimeToFileTime(time: *const SystemTime, ticks: *u64) callconv(.winapi) i32;
    extern "kernel32" fn SystemTimeToTzSpecificLocalTimeEx(zone: ?*const anyopaque, utc: *const SystemTime, local: *SystemTime) callconv(.winapi) i32;
    extern "kernel32" fn GetTimeZoneInformation(zone: *Zone) callconv(.winapi) u32;
    extern "kernel32" fn LoadLibraryA(name: [*:0]const u8) callconv(.winapi) ?*anyopaque;
    extern "kernel32" fn GetProcAddress(library: *anyopaque, name: [*:0]const u8) callconv(.winapi) ?*const anyopaque;
};
