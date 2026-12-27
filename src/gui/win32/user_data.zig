//! Ties a window to what it belongs to, for its window procedure.
const w = @import("constants.zig");

/// `it` must not move until `clear`.
pub fn set(handle: w.Handle, it: *anyopaque) void {
    _ = w.SetWindowLongPtrA(handle, w.user_data, @bitCast(@intFromPtr(it)));
}

/// Before the window is destroyed.
pub fn clear(handle: w.Handle) void {
    _ = w.SetWindowLongPtrA(handle, w.user_data, 0);
}

/// Null before `set` and after `clear`. `T` is what was set.
pub fn of(comptime T: type, handle: w.Handle) ?*T {
    const address: usize = @bitCast(w.GetWindowLongPtrA(handle, w.user_data));
    return @ptrFromInt(address);
}
