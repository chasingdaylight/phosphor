//! The screens of the computer.
const std = @import("std");
const w = @import("win32").everything;

/// The screen that most of a window is on; null if the system refuses.
pub fn of(window: ?w.HWND) ?w.MONITORINFO {
    return infoOf(w.MonitorFromWindow(window, w.MONITOR_DEFAULTTONEAREST));
}

fn infoOf(screen: ?w.HMONITOR) ?w.MONITORINFO {
    var info = std.mem.zeroes(w.MONITORINFO);
    info.cbSize = @sizeOf(w.MONITORINFO);
    return if (w.GetMonitorInfoA(screen, &info) != 0) info else null;
}

const Search = struct { windows: []const ?w.HWND, found: ?w.HMONITOR = null };

/// A screen that none of these windows is on; null if there is none.
pub fn unusedScreen(windows: []const ?w.HWND) ?w.MONITORINFO {
    var search: Search = .{ .windows = windows };
    _ = w.EnumDisplayMonitors(null, null, checkScreen, @bitCast(@intFromPtr(&search)));
    return infoOf(search.found orelse return null);
}

/// Called with each screen; 0 ends the search.
fn checkScreen(screen: ?w.HMONITOR, _: ?w.HDC, _: ?*w.RECT, context: isize) callconv(.winapi) i32 {
    const search: *Search = @ptrFromInt(@as(usize, @bitCast(context)));
    for (search.windows) |window| {
        if (window != null and w.MonitorFromWindow(window, w.MONITOR_DEFAULTTONEAREST) == screen) return 1;
    }
    search.found = screen;
    return 0;
}
