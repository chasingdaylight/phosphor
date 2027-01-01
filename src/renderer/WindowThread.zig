//! The thread that has the renderer's windows and does nothing else. Windows
//! joins its input queue to that of the operator window that they are in: if
//! the thread that draws had them, every key would wait for the screen.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("../gui/win32/extra.zig");

const WindowThread = @This();

const class_name = "phosphor window thread";

/// What `CreateWindowExA` gets.
pub const CreateParams = struct { extended: w.WINDOW_EX_STYLE, class: [*:0]const u8, title: [*:0]const u8, style: w.WINDOW_STYLE, rect: w.RECT, parent: ?w.HWND };

const create_message = w.WM_USER;
const destroy_message = w.WM_USER + 1;
const quit_message = w.WM_USER + 2;

/// Its own window, which takes the wishes; nobody sees it.
message_window: ?w.HWND = null,
started: std.Io.Event = .unset,
thread: std.Thread = undefined,

/// `it` must not move until `end`.
pub fn begin(it: *WindowThread, io: std.Io) error{WindowSystem}!void {
    it.thread = std.Thread.spawn(.{}, run, .{ it, io }) catch return error.WindowSystem;
    it.started.waitUncancelable(io);
    if (it.message_window != null) return;
    it.thread.join();
    return error.WindowSystem;
}

/// Its windows go with it.
pub fn end(it: *WindowThread) void {
    _ = w.SendMessageW(it.message_window, quit_message, 0, 0);
    it.thread.join();
}

/// Null if the system refuses.
pub fn create(it: *const WindowThread, params: *const CreateParams) ?w.HWND {
    return @ptrFromInt(@as(usize, @bitCast(w.SendMessageW(it.message_window, create_message, 0, @bitCast(@intFromPtr(params))))));
}

pub fn destroy(it: *const WindowThread, window: ?w.HWND) void {
    _ = w.SendMessageW(it.message_window, destroy_message, @intFromPtr(window), 0);
}

fn run(it: *WindowThread, io: std.Io) void {
    const instance = w.GetModuleHandleA(null);
    if (extra.register(u8, class_name, procedure, null)) it.message_window = w.CreateWindowExA(.{}, class_name, "", .{}, 0, 0, 0, 0, w.HWND_MESSAGE, null, instance, null);
    const ready = it.message_window != null;
    it.started.set(io);
    if (!ready) return;
    var message: w.MSG = undefined;
    while (w.GetMessageW(&message, null, 0, 0) > 0) _ = w.DispatchMessageW(&message);
}

fn procedure(handle: w.HWND, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    switch (id) {
        create_message => {
            const params: *const CreateParams = @ptrFromInt(@as(usize, @bitCast(lparam)));
            const rect = params.rect;
            return @bitCast(@intFromPtr(w.CreateWindowExA(params.extended, params.class, params.title, params.style, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, params.parent, null, w.GetModuleHandleA(null), null)));
        },
        destroy_message => return w.DestroyWindow(@ptrFromInt(wparam)),
        quit_message => {
            w.PostQuitMessage(0);
            return 0;
        },
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
}
