//! Shows a dialog, an editor, or the help window. While the pictures of
//! the documentation are made, these windows must stay off the screen and
//! leave the keys alone.
const w = @import("win32").everything;

/// A window that is never shown and far off the screen; the windows shown
/// here then belong to it. Null to show them as usual.
pub var offscreen_owner: ?w.HWND = null;

pub fn normal(handle: ?w.HWND) void {
    const owner = offscreen_owner orelse {
        _ = w.ShowWindow(handle, w.SW_SHOWNORMAL);
        return;
    };
    // An owned window has no button in the taskbar.
    if (w.GetWindow(handle, w.GW_OWNER) == null) _ = w.SetWindowLongPtrW(handle, w.GWLP_HWNDPARENT, @bitCast(@intFromPtr(owner)));
    _ = w.ShowWindow(handle, w.SW_SHOWNOACTIVATE);
}

/// Gives a control the keys.
pub fn focus(control: ?w.HWND) void {
    if (offscreen_owner == null) _ = w.SetFocus(control);
}
