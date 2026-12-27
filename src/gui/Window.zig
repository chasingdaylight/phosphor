//! One maximized window: shows a canvas and collects input.
const std = @import("std");
const w = @import("win32/constants.zig");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const dark = @import("win32/dark.zig");
const user_data = @import("win32/user_data.zig");
const Form = @import("Form.zig");
const Surface = @import("Surface.zig");
const menu = @import("menu.zig");
const timing = @import("../constants/frames.zig");
const Full = @import("../cli/gui.zig").Full;
const Key = @import("../console/Console.zig").Key;

const Window = @This();

pub const Event = union(enum) {
    char: u8,
    key: Key,
    /// A key with Shift: selects.
    mark: Key,
    cut,
    copy,
    paste,
    select_all,
    /// The right mouse button.
    context: At,
    /// The window lost the keyboard focus.
    blur,
    /// F11, or Shift+F11 for the audience view.
    full: Full,
    menu: menu.Command,
    move: At,
    /// The mouse button is up: let go of anything held.
    up,
    down: At,
    /// In lines; up is positive.
    wheel: struct { at: At, lines: i32 },

    pub const At = struct { x: i32, y: i32 };
};

const max_events = 256;

handle: w.Handle = null,
events: [max_events]Event = undefined,
count: usize = 0,
bar: w.Handle = null,
closed: bool = false,
/// What was last shown, for when the system asks for it again.
shown: ?*Canvas = null,
/// Null: GDI copies the canvas to the window.
surface: ?Surface = null,
wheel: i32 = 0,
/// Keys held down, by system code; letters are capitals.
held: [256]bool = @splat(false),
/// How to leave the full screen; null while not in it.
before: ?Before = null,
/// Called repeatedly while the system runs its own loop, as for a menu, a
/// system dialog, or a window being moved.
waiting: ?Waiting = null,

pub const Waiting = struct { context: *anyopaque, call: *const fn (context: *anyopaque) void };

/// The timer that drives `waiting`.
const waiting_timer = 1;

const Before = struct { style: isize, placement: w.Placement };

/// `window` must not move afterward.
pub fn open(window: *Window, title: [*:0]const u8) Canvas.Error!void {
    _ = w.SetProcessDpiAwarenessContext(w.dpi_per_monitor);
    dark.begin();
    const instance = w.GetModuleHandleA(null);
    const class: w.Class = .{
        .procedure = procedure,
        .instance = instance,
        .icon = w.LoadIconA(instance, w.program_icon),
        .cursor = w.LoadCursorA(null, w.arrow),
        .name = "phosphor",
    };
    if (w.RegisterClassExA(&class) == 0) return error.WindowSystem;
    const at = w.use_default;
    window.bar = menu.make();
    window.handle = w.CreateWindowExA(0, class.name, title, w.overlapped_window | w.clip_children, at, at, at, at, null, window.bar, instance, null) orelse return error.WindowSystem;
    dark.window(window.handle);
    user_data.set(window.handle, window);
    _ = w.SetTimer(window.handle, waiting_timer, timing.waiting_period, null);
    _ = w.ShowWindow(window.handle, w.show_maximized);
}

pub fn close(window: *Window) void {
    window.dropSurface();
    if (window.handle) |handle| {
        user_data.clear(handle);
        _ = w.DestroyWindow(handle);
    }
    window.handle = null;
}

/// Shows the canvas through the GPU from now on. Needed if another process
/// draws in this window.
pub fn useGpu(window: *Window) Surface.Error!void {
    window.surface = try .init(w.GetModuleHandleA(null), window.handle);
}

fn dropSurface(window: *Window) void {
    if (window.surface) |*surface| surface.deinit();
    window.surface = null;
}

/// Width and height inside the frame; null if minimized.
pub fn size(window: *const Window) ?[2]u32 {
    var rect: w.Rect = .{};
    if (w.IsIconic(window.handle) != 0 or w.GetClientRect(window.handle, &rect) == 0) return null;
    if (rect.right < 1 or rect.bottom < 1) return null;
    return .{ @intCast(rect.right), @intCast(rect.bottom) };
}

/// Covers the screen that the window is on, or goes back.
pub fn toggleFull(window: *Window) void {
    if (window.before) |before| {
        _ = w.SetMenu(window.handle, window.bar);
        _ = w.SetWindowLongPtrA(window.handle, w.style_data, before.style);
        _ = w.SetWindowPlacement(window.handle, &before.placement);
        _ = w.SetWindowPos(window.handle, null, 0, 0, 0, 0, w.apply_style | w.keep_size | w.keep_place);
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
    // The window procedure itself is not a wide one.
    _ = w.DefWindowProcW(window.handle, w.wm.set_text, 0, @bitCast(@intFromPtr(title)));
}

/// 1 at the system's 100 percent.
pub fn scale(window: *const Window) f64 {
    return @as(f64, @floatFromInt(@max(w.GetDpiForWindow(window.handle), w.usual_dpi / 2))) / w.usual_dpi;
}

/// The events since the last call; valid until the next.
pub fn poll(window: *Window) []const Event {
    window.count = 0;
    var message: w.Message = .{};
    while (window.count < max_events - 1 and w.PeekMessageW(&message, null, 0, 0, w.peek_remove) != 0) {
        // This loop needs no timer; `procedure` gets it only from other loops.
        if (message.id == w.wm.timer and message.window == window.handle) continue;
        const root = w.GetAncestor(message.window, w.root_window);
        if (Form.isOne(root) and w.IsDialogMessageW(root, &message) != 0) continue;
        _ = w.TranslateMessage(&message);
        _ = w.DispatchMessageW(&message);
    }
    return window.events[0..window.count];
}

/// Shows what is new on the canvas. The pictures of the renderer lie over it.
/// After an error, GDI goes on.
pub fn present(window: *Window, canvas: *Canvas, changed: bool) Surface.Error!void {
    window.shown = canvas;
    if (window.surface) |*surface| {
        errdefer window.dropSurface();
        try surface.show(canvas, changed);
    } else if (changed) {
        const context = w.GetDC(window.handle);
        if (canvas.parts) |parts| for (parts) |box| blit(context, canvas, box) else blit(context, canvas, canvas.whole());
        _ = w.ReleaseDC(window.handle, context);
    }
}

fn blit(context: w.Handle, canvas: *Canvas, box: Box) void {
    _ = w.BitBlt(context, box.x, box.y, box.width, box.height, canvas.context, box.x, box.y, w.source_copy);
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

/// Puts text on the clipboard; if the system refuses, nothing changes.
pub fn setClipboard(window: *Window, words: []const u8) void {
    const memory = w.GlobalAlloc(w.movable, words.len + 1) orelse return;
    const room = w.GlobalLock(memory) orelse {
        _ = w.GlobalFree(memory);
        return;
    };
    @memcpy(room[0..words.len], words);
    room[words.len] = 0;
    _ = w.GlobalUnlock(memory);
    if (w.OpenClipboard(window.handle) != 0) {
        defer _ = w.CloseClipboard();
        _ = w.EmptyClipboard();
        // From here on the system owns it.
        if (w.SetClipboardData(w.clipboard_text, memory) != null) return;
    }
    _ = w.GlobalFree(memory);
}

/// Shows the Edit menu at a point; the choice arrives as an event.
pub fn showEditMenu(window: *Window, at: Event.At) void {
    var point: w.Point = .{ .x = at.x, .y = at.y };
    _ = w.ClientToScreen(window.handle, &point);
    _ = w.TrackPopupMenu(w.GetSubMenu(window.bar, menu.edit_place), 0, point.x, point.y, 0, window.handle, null);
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
        w.key.backspace => .backspace,
        w.key.tab => .tab,
        w.key.enter => .enter,
        w.key.escape => .escape,
        w.key.page_up => .page_up,
        w.key.page_down => .page_down,
        w.key.end => .end,
        w.key.home => .home,
        w.key.left => .left,
        w.key.up => .up,
        w.key.right => .right,
        w.key.down => .down,
        w.key.delete => .delete,
        else => null,
    };
}

fn place(lparam: isize) Event.At {
    const bits: u32 = @truncate(@as(usize, @bitCast(lparam)));
    return .{ .x = @as(i16, @bitCast(@as(u16, @truncate(bits)))), .y = @as(i16, @bitCast(@as(u16, @truncate(bits >> 16)))) };
}

const lines_per_notch = 3;

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const window = user_data.of(Window, handle) orelse return w.DefWindowProcA(handle, id, wparam, lparam);
    if (dark.answer(handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.wm.close => window.closed = true,
        w.wm.timer => if (window.waiting) |it| it.call(it.context),
        w.wm.command => window.push(.{ .menu = @fromBackingInt(@as(u16, @truncate(wparam))) }),
        w.wm.erase_background => return 1,
        w.wm.paint => {
            var paint: w.Paint = .{};
            const context = w.BeginPaint(handle, &paint);
            if (window.surface) |*surface| surface.owed = true else if (window.shown) |canvas| blit(context, canvas, canvas.whole());
            _ = w.EndPaint(handle, &paint);
        },
        w.wm.key_down => {
            window.held[wparam & 0xff] = true;
            if (wparam == w.key.f11) window.push(.{ .full = if (w.GetKeyState(w.key.shift) < 0) .audience else .dome }) else if (keyOf(wparam)) |key| window.push(if (w.GetKeyState(w.key.shift) < 0 and key.moves()) .{ .mark = key } else .{ .key = key });
        },
        w.wm.key_up => window.held[wparam & 0xff] = false,
        w.wm.kill_focus => {
            window.held = @splat(false);
            window.push(.blur);
        },
        w.wm.mouse_move => window.push(.{ .move = place(lparam) }),
        w.wm.char => switch (wparam) {
            w.char_cut => window.push(.cut),
            w.char_copy => window.push(.copy),
            w.char_paste => window.push(.paste),
            w.char_select_all => window.push(.select_all),
            32...126 => window.push(.{ .char = @intCast(wparam) }),
            else => {},
        },
        w.wm.right_up => window.push(.{ .context = place(lparam) }),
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
            const notches = @divTrunc(window.wheel, w.wheel_notch);
            window.wheel -= notches * w.wheel_notch;
            if (notches != 0) window.push(.{ .wheel = .{ .at = .{ .x = point.x, .y = point.y }, .lines = notches * lines_per_notch } });
        },
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
    return 0;
}
