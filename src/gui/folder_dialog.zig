//! The system's window for choosing a folder.
const w = @import("win32.zig");

/// Puts the folder chosen, if any, into the text box.
pub fn choose(owner: w.Handle, box: w.Handle) void {
    if (w.CoInitializeEx(null, w.apartment) >= 0) {
        defer w.CoUninitialize();
        const list = w.SHBrowseForFolderW(&.{ .owner = owner, .title = w.wide("Choose the folder"), .flags = w.folders_only }) orelse return;
        defer w.CoTaskMemFree(list);
        var path: [w.max_path:0]u16 = undefined;
        if (w.SHGetPathFromIDListW(list, &path) != 0) _ = w.SetWindowTextW(box, &path);
    }
}
