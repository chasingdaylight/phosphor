//! The system dialog for choosing a folder or a file.
const w = @import("win32").everything;

/// Puts the chosen folder, if any, into the text box.
pub fn choose(owner: ?w.HWND, box: ?w.HWND) void {
    _ = showDialog(owner, box, .{ .PICKFOLDERS = 1, .FORCEFILESYSTEM = 1 }, w.L("Choose the folder"));
}

/// The same for a file. False if none was chosen.
pub fn chooseFile(owner: ?w.HWND, box: ?w.HWND) bool {
    return showDialog(owner, box, .{ .FORCEFILESYSTEM = 1, .FILEMUSTEXIST = 1 }, w.L("Choose the file"));
}

fn showDialog(owner: ?w.HWND, box: ?w.HWND, options: w.FILEOPENDIALOGOPTIONS, title: [*:0]const u16) bool {
    if (w.CoInitializeEx(null, w.COINIT_APARTMENTTHREADED).failed) return false;
    defer w.CoUninitialize();
    var instance: *anyopaque = undefined;
    if (w.CoCreateInstance(w.CLSID_FileOpenDialog, null, w.CLSCTX_INPROC_SERVER, w.IID_IFileOpenDialog, &instance).failed) return false;
    const dialog: *w.IFileOpenDialog = @ptrCast(@alignCast(instance));
    defer _ = dialog.IUnknown.Release();
    _ = dialog.IFileDialog.SetOptions(options);
    _ = dialog.IFileDialog.SetTitle(title);
    if (dialog.IModalWindow.Show(owner).failed) return false;
    var result: ?*w.IShellItem = null;
    if (dialog.IFileDialog.GetResult(&result).failed) return false;
    const item = result orelse return false;
    defer _ = item.IUnknown.Release();
    var path: ?[*:0]u16 = null;
    if (item.GetDisplayName(w.SIGDN_FILESYSPATH, &path).failed) return false;
    defer w.CoTaskMemFree(path);
    return if (path) |it| w.SetWindowTextW(box, it) != 0 else false;
}
