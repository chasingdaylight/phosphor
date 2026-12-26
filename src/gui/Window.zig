//! One maximized window: shows a canvas and collects input.
const std = @import("std");
const w = @import("win32.zig");
const Canvas = @import("Canvas.zig");
const menu = @import("menu.zig");
const Key = @import("../console/Console.zig").Key;

const Window = @This();

pub const Event = union(enum) {
    char: u8,
    key: Key,
    paste,
    /// F11.
    full,
    menu: menu.Command,
    move: At,
    /// Something held must be let go: the mouse button is up.
    up,
    down: At,
    /// Lines, up is positive.
    wheel: struct { at: At, lines: i32 },

    pub const At = struct { x: i32, y: i32 };
};

const max_events = 256;

handle: w.Handle = null,
events: [max_events]Event = undefined,
count: usize = 0,
bar: w.Handle = null,
/// An open dialog, whose keys go to it.
dialog: w.Handle = null,
closed: bool = false,
/// What was last shown, for when the system wants it again.
shown: ?*Canvas = null,
wheel: i32 = 0,
/// Keys held down, by the system's codes; letters are their capitals.
held: [256]bool = @splat(false),
/// How to go back from the full screen; null while not on it.
before: ?Before = null,

const Before = struct { style: isize, placement: w.Placement };

/// `window` must not move afterward.
pub fn open(window: *Window, title: [*:0]const u8) Canvas.Error!void {
    _ = w.SetProcessDpiAwarenessContext(w.dpi_per_monitor);
    const instance = w.GetModuleHandleA(null);
    const class: w.Class = .{
        .procedure = procedure,
        .instance = instance,
        .cursor = w.LoadCursorA(null, w.arrow),
        .name = "phosphor",
    };
    if (w.RegisterClassExA(&class) == 0) return error.WindowSystem;
    const at = w.use_default;
    window.bar = menu.make();
    window.handle = w.CreateWindowExA(0, class.name, title, w.overlapped_window, at, at, at, at, null, window.bar, instance, null) orelse return error.WindowSystem;
    _ = w.SetWindowLongPtrA(window.handle, w.user_data, @bitCast(@intFromPtr(window)));
    _ = w.ShowWindow(window.handle, w.show_maximized);
}

pub fn close(window: *Window) void {
    if (window.handle) |handle| {
        _ = w.SetWindowLongPtrA(handle, w.user_data, 0);
        _ = w.DestroyWindow(handle);
    }
    window.handle = null;
}

/// Width and height inside the frame; null while minimized.
pub fn size(window: *const Window) ?[2]u32 {
    var rect: w.Rect = .{};
    if (w.IsIconic(window.handle) != 0 or w.GetClientRect(window.handle, &rect) == 0) return null;
    if (rect.right < 1 or rect.bottom < 1) return null;
    return .{ @intCast(rect.right), @intCast(rect.bottom) };
}

/// Covers the screen the window is on, or goes back.
pub fn toggleFull(window: *Window) void {
    if (window.before) |before| {
        _ = w.SetMenu(window.handle, window.bar);
        _ = w.SetWindowLongPtrA(window.handle, w.style_data, before.style);
        _ = w.SetWindowPlacement(window.handle, &before.placement);
        _ = w.SetWindowPos(window.handle, null, 0, 0, 0, 0, w.apply_style | 0x0001 | 0x0002);
        window.before = null;
        return;
    }
    var info: w.MonitorInfo = .{};
    var before: Before = .{ .style = w.GetWindowLongPtrA(window.handle, w.style_data), .placement = .{} };
    if (w.GetWindowPlacement(window.handle, &before.placement) == 0) return;
    if (w.GetMonitorInfoA(w.MonitorFromWindow(window.handle, w.nearest_monitor), &info) == 0) return;
    window.before = before;
    const all = info.monitor;
    _ = w.SetMenu(window.handle, null);
    _ = w.SetWindowLongPtrA(window.handle, w.style_data, before.style & ~@as(isize, w.overlapped_window | w.maximized_style));
    _ = w.SetWindowPos(window.handle, null, all.left, all.top, all.right - all.left, all.bottom - all.top, w.apply_style);
}

pub fn setTitle(window: *Window, title: [*:0]const u16) void {
    // The window's own procedure is not a wide one.
    _ = w.DefWindowProcW(window.handle, 0x000c, 0, @bitCast(@intFromPtr(title)));
}

/// 1 at the system's 100 percent.
pub fn scale(window: *const Window) f64 {
    return @as(f64, @floatFromInt(@max(w.GetDpiForWindow(window.handle), 48))) / 96;
}

/// What happened since the last call; valid until the next.
pub fn poll(window: *Window) []const Event {
    window.count = 0;
    var message: w.Message = .{};
    while (window.count < max_events - 1 and w.PeekMessageW(&message, null, 0, 0, w.peek_remove) != 0) {
        if (window.dialog != null and w.IsDialogMessageW(window.dialog, &message) != 0) continue;
        _ = w.TranslateMessage(&message);
        _ = w.DispatchMessageW(&message);
    }
    return window.events[0..window.count];
}

/// Shows the canvas and waits for the screen's next refresh. False if
/// the system cannot say when that is.
pub fn present(window: *Window, canvas: *Canvas) bool {
    window.shown = canvas;
    const context = w.GetDC(window.handle);
    blit(context, canvas);
    _ = w.ReleaseDC(window.handle, context);
    return w.DwmFlush() == 0;
}

fn blit(context: w.Handle, canvas: *Canvas) void {
    _ = w.BitBlt(context, 0, 0, @intCast(canvas.width), @intCast(canvas.height), canvas.context, 0, 0, w.source_copy);
}

/// The text on the clipboard, copied to `gpa`; null if there is none.
pub fn clipboard(window: *Window, gpa: std.mem.Allocator) error{OutOfMemory}!?[]u8 {
    if (w.OpenClipboard(window.handle) == 0) return null;
    defer _ = w.CloseClipboard();
    const data = w.GetClipboardData(w.clipboard_text) orelse return null;
    const words = w.GlobalLock(data) orelse return null;
    defer _ = w.GlobalUnlock(data);
    return try gpa.dupe(u8, std.mem.span(words));
}

fn push(window: *Window, event: Event) void {
    // Only the last of several moves matters.
    if (event == .move and window.count > 0 and window.events[window.count - 1] == .move) window.count -= 1;
    if (window.count == max_events) return;
    window.events[window.count] = event;
    window.count += 1;
}

fn keyOf(code: usize) ?Key {
    return switch (code) {
        0x08 => .backspace,
        0x09 => .tab,
        0x0d => .enter,
        0x1b => .escape,
        0x21 => .page_up,
        0x22 => .page_down,
        0x23 => .end,
        0x24 => .home,
        0x25 => .left,
        0x26 => .up,
        0x27 => .right,
        0x28 => .down,
        0x2e => .delete,
        else => null,
    };
}

fn place(lparam: isize) Event.At {
    const bits: u32 = @truncate(@as(usize, @bitCast(lparam)));
    return .{ .x = @as(i16, @bitCast(@as(u16, @truncate(bits)))), .y = @as(i16, @bitCast(@as(u16, @truncate(bits >> 16)))) };
}

const f11 = 0x7a;
const ctrl_v = 0x16;
const wheel_notch = 120;
const lines_per_notch = 3;

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const address: usize = @bitCast(w.GetWindowLongPtrA(handle, w.user_data));
    if (address == 0) return w.DefWindowProcA(handle, id, wparam, lparam);
    const window: *Window = @ptrFromInt(address);
    switch (id) {
        w.wm.close => window.closed = true,
        w.wm.command => window.push(.{ .menu = @fromBackingInt(@as(u16, @truncate(wparam))) }),
        w.wm.erase_background => return 1,
        w.wm.paint => {
            var paint: w.Paint = .{};
            const context = w.BeginPaint(handle, &paint);
            if (window.shown) |canvas| blit(context, canvas);
            _ = w.EndPaint(handle, &paint);
        },
        w.wm.key_down => {
            window.held[wparam & 0xff] = true;
            if (wparam == f11) window.push(.full) else if (keyOf(wparam)) |key| window.push(.{ .key = key });
        },
        w.wm.key_up => window.held[wparam & 0xff] = false,
        w.wm.kill_focus => window.held = @splat(false),
        w.wm.mouse_move => window.push(.{ .move = place(lparam) }),
        w.wm.char => if (wparam == ctrl_v) window.push(.paste) else if (wparam >= 32 and wparam < 127) window.push(.{ .char = @intCast(wparam) }),
        w.wm.left_down => {
            _ = w.SetCapture(handle);
            window.push(.{ .down = place(lparam) });
        },
        w.wm.left_up => {
            _ = w.ReleaseCapture();
            window.push(.up);
        },
        w.wm.wheel => {
            const at = place(lparam);
            var point: w.Point = .{ .x = at.x, .y = at.y };
            _ = w.ScreenToClient(handle, &point);
            window.wheel += @as(i16, @bitCast(@as(u16, @truncate(wparam >> 16))));
            const notches = @divTrunc(window.wheel, wheel_notch);
            window.wheel -= notches * wheel_notch;
            if (notches != 0) window.push(.{ .wheel = .{ .at = .{ .x = point.x, .y = point.y }, .lines = notches * lines_per_notch } });
        },
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
    return 0;
}
