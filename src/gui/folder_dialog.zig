//! The system's window for choosing a folder or a file.
const com = @import("com.zig");
const w = @import("win32/constants.zig");

const Object = com.Object;

const code = w.file_dialog;
const call = code.call;

/// Puts the folder chosen, if any, into the text box.
pub fn choose(owner: w.Handle, box: w.Handle) void {
    _ = ask(owner, box, code.folders_only, w.wide("Choose the folder"));
}

/// The same for a file. False if none was chosen.
pub fn chooseFile(owner: w.Handle, box: w.Handle) bool {
    return ask(owner, box, code.files_only, w.wide("Choose the file"));
}

fn ask(owner: w.Handle, box: w.Handle, options: u32, title: [*:0]const u16) bool {
    if (w.CoInitializeEx(null, w.apartment) < 0) return false;
    defer w.CoUninitialize();
    var made: ?Object = null;
    if (w.CoCreateInstance(&code.class, null, w.in_process, &code.id, &made) < 0) return false;
    const dialog = made orelse return false;
    defer com.free(dialog);
    _ = com.method(dialog, call.set_options, fn (Object, u32) callconv(.winapi) i32)(dialog, options);
    _ = com.method(dialog, call.set_title, fn (Object, [*:0]const u16) callconv(.winapi) i32)(dialog, title);
    if (com.method(dialog, call.show, fn (Object, w.Handle) callconv(.winapi) i32)(dialog, owner) < 0) return false;
    var result: ?Object = null;
    if (com.method(dialog, call.result, fn (Object, *?Object) callconv(.winapi) i32)(dialog, &result) < 0) return false;
    const folder = result orelse return false;
    defer com.free(folder);
    var path: ?[*:0]u16 = null;
    if (com.method(folder, call.name, fn (Object, i32, *?[*:0]u16) callconv(.winapi) i32)(folder, code.file_path, &path) < 0) return false;
    defer w.CoTaskMemFree(path);
    return if (path) |it| w.SetWindowTextW(box, it) != 0 else false;
}
