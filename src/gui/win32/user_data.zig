//! Ties a window to its owner object, for its window procedure.
const w = @import("win32").everything;

/// `it` must not move until `clear`.
pub fn set(handle: ?w.HWND, it: *anyopaque) void {
    _ = w.SetWindowLongPtrA(handle, w.GWLP_USERDATA, @bitCast(@intFromPtr(it)));
}

/// Call before the window is destroyed.
pub fn clear(handle: ?w.HWND) void {
    _ = w.SetWindowLongPtrA(handle, w.GWLP_USERDATA, 0);
}

/// Null before `set` and after `clear`. `T` is the type that was set.
pub fn of(comptime T: type, handle: ?w.HWND) ?*T {
    const address: usize = @bitCast(w.GetWindowLongPtrA(handle, w.GWLP_USERDATA));
    return @ptrFromInt(address);
}
