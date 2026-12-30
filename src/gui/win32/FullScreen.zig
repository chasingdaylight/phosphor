//! Lets a window cover the screen that it is on, and go back.
const std = @import("std");
const w = @import("win32").everything;
const screens = @import("screens.zig");

const FullScreen = @This();

/// What a window has that does not cover the screen.
const frame_styles: isize = @as(u32, @bitCast(w.WS_OVERLAPPEDWINDOW)) | @as(u32, @bitCast(w.WS_MAXIMIZE));

/// How the window was before.
style: isize,
placement: w.WINDOWPLACEMENT,

/// Null if the system refuses.
pub fn enter(window: ?w.HWND) ?FullScreen {
    const saved: FullScreen = .{ .style = w.GetWindowLongPtrA(window, w.GWL_STYLE), .placement = placementOf(window) orelse return null };
    const monitor = (screens.of(window) orelse return null).rcMonitor;
    _ = w.SetWindowLongPtrA(window, w.GWL_STYLE, saved.style & ~frame_styles);
    _ = w.SetWindowPos(window, null, monitor.left, monitor.top, monitor.right - monitor.left, monitor.bottom - monitor.top, .{ .DRAWFRAME = 1, .NOZORDER = 1, .SHOWWINDOW = 1 });
    return saved;
}

pub fn restore(saved: *const FullScreen, window: ?w.HWND) void {
    _ = w.SetWindowLongPtrA(window, w.GWL_STYLE, saved.style);
    _ = w.SetWindowPlacement(window, &saved.placement);
    _ = w.SetWindowPos(window, null, 0, 0, 0, 0, .{ .DRAWFRAME = 1, .NOZORDER = 1, .SHOWWINDOW = 1, .NOSIZE = 1, .NOMOVE = 1 });
}

/// Where a window is, for `SetWindowPlacement`; null if the system refuses.
pub fn placementOf(window: ?w.HWND) ?w.WINDOWPLACEMENT {
    var placement = std.mem.zeroes(w.WINDOWPLACEMENT);
    placement.length = @sizeOf(w.WINDOWPLACEMENT);
    return if (w.GetWindowPlacement(window, &placement) != 0) placement else null;
}
