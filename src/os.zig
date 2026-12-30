//! What Phosphor needs from the operating system beyond `std`, except the
//! window (`gui/`). Only Windows for now.
const std = @import("std");
const sysinfo = @import("builtin");
const win32 = @import("win32").everything;
const windows_time_constants = @import("constants/windows_time.zig");

const windows = sysinfo.target.os.tag == .windows;

/// Loads a system library and finds `symbol` in it; null if either is
/// missing. The library is never unloaded.
pub fn findSymbol(library: [*:0]const u8, symbol: [*:0]const u8) ?*const anyopaque {
    if (!windows) return null;
    return win32.GetProcAddress(win32.LoadLibraryA(library) orelse return null, symbol);
}

/// Seconds that the local time of this computer is ahead of Universal Time,
/// at a time in seconds since the start of 1970. Uses the daylight saving time rules
/// of that year as far as the system knows them; 0 if unknown.
pub fn localTimeOffsetAt(seconds: f64) f64 {
    if (!windows) return 0;
    const ticks = (seconds + windows_time_constants.seconds_to_1970) * windows_time_constants.ticks_per_second;
    if (!(ticks > windows_time_constants.first_ticks and ticks < windows_time_constants.last_ticks)) return standardOffset();
    const universal: win32.FILETIME = .{ .dwLowDateTime = @truncate(@as(u64, @intFromFloat(ticks))), .dwHighDateTime = @intCast(@as(u64, @intFromFloat(ticks)) >> 32) };
    var utc: win32.SYSTEMTIME = undefined;
    var local: win32.SYSTEMTIME = undefined;
    var local_file_time: win32.FILETIME = undefined;
    if (win32.FileTimeToSystemTime(&universal, &utc) == 0) return standardOffset();
    if (win32.SystemTimeToTzSpecificLocalTimeEx(null, &utc, &local) == 0) return standardOffset();
    if (win32.SystemTimeToFileTime(&local, &local_file_time) == 0) return standardOffset();
    // Both are in whole milliseconds, or `local_file_time` is.
    const offset_seconds = (@as(f64, @floatFromInt(ticksOf(local_file_time))) - ticks) / windows_time_constants.ticks_per_second;
    return @round(offset_seconds / std.time.s_per_min) * std.time.s_per_min;
}

/// In units of 100 nanoseconds.
pub fn ticksOf(time: win32.FILETIME) u64 {
    return @as(u64, time.dwHighDateTime) << 32 | time.dwLowDateTime;
}

fn standardOffset() f64 {
    var zone: win32.TIME_ZONE_INFORMATION = undefined;
    if (win32.GetTimeZoneInformation(&zone) == win32.TIME_ZONE_ID_INVALID) return 0;
    // In minutes that local time is behind Universal Time.
    return -@as(f64, @floatFromInt(zone.Bias + zone.StandardBias)) * std.time.s_per_min;
}
