//! The thread that has the renderer's windows and does nothing else. Windows
//! joins its input queue to that of the operator window that they are in: if
//! the thread that draws had them, every key would wait for the screen.
const std = @import("std");
const w = @import("../gui/win32/constants.zig");

const WindowThread = @This();

const class_name = "phosphor window thread";

/// What `CreateWindowExA` gets.
pub const Wish = struct { extended: u32, class: [*:0]const u8, title: [*:0]const u8, style: u32, rect: w.Rect, parent: w.Handle };

const make = w.wm.user;
const drop = w.wm.user + 1;
const leave = w.wm.user + 2;

/// Its own window, which takes the wishes; nobody sees it.
desk: w.Handle = null,
begun: std.Io.Event = .unset,
thread: std.Thread = undefined,

/// `it` must not move until `end`.
pub fn begin(it: *WindowThread, io: std.Io) error{WindowSystem}!void {
    it.thread = std.Thread.spawn(.{}, run, .{ it, io }) catch return error.WindowSystem;
    it.begun.waitUncancelable(io);
    if (it.desk != null) return;
    it.thread.join();
    return error.WindowSystem;
}

/// Its windows go with it.
pub fn end(it: *WindowThread) void {
    _ = w.SendMessageW(it.desk, leave, 0, 0);
    it.thread.join();
}

/// Null if the system refuses.
pub fn create(it: *const WindowThread, wish: *const Wish) w.Handle {
    return @ptrFromInt(@as(usize, @bitCast(w.SendMessageW(it.desk, make, 0, @bitCast(@intFromPtr(wish))))));
}

pub fn destroy(it: *const WindowThread, window: w.Handle) void {
    _ = w.SendMessageW(it.desk, drop, @intFromPtr(window), 0);
}

fn run(it: *WindowThread, io: std.Io) void {
    const instance = w.GetModuleHandleA(null);
    const class: w.Class = .{ .procedure = procedure, .instance = instance, .name = class_name };
    if (w.RegisterClassExA(&class) != 0) it.desk = w.CreateWindowExA(0, class_name, "", 0, 0, 0, 0, 0, w.message_only, null, instance, null);
    const ready = it.desk != null;
    it.begun.set(io);
    if (!ready) return;
    var message: w.Message = .{};
    while (w.GetMessageW(&message, null, 0, 0) > 0) _ = w.DispatchMessageW(&message);
}

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    switch (id) {
        make => {
            const wish: *const Wish = @ptrFromInt(@as(usize, @bitCast(lparam)));
            const rect = wish.rect;
            return @bitCast(@intFromPtr(w.CreateWindowExA(wish.extended, wish.class, wish.title, wish.style, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, wish.parent, null, w.GetModuleHandleA(null), null)));
        },
        drop => return w.DestroyWindow(@ptrFromInt(wparam)),
        leave => {
            w.PostQuitMessage(0);
            return 0;
        },
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
}
