//! One maximized window: shows a canvas and collects input.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const dark = @import("win32/dark.zig");
const user_data = @import("win32/user_data.zig");
const Form = @import("Form.zig");
const FullScreen = @import("win32/FullScreen.zig");
const Step = @import("Stepping.zig").Step;
const Surface = @import("Surface.zig");
const menu = @import("menu.zig");
const timing = @import("../constants/frames.zig");
const layout_constants = @import("../constants/layout.zig");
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
    /// Alt+Left or Alt+Right, with Shift for a longer step.
    step: Step,
    /// F11, or Shift+F11 for the theater view.
    full: Full,
    menu: menu.Command,
    move: At,
    /// The left mouse button is up: let go of anything held.
    up,
    down: At,
    /// The second press of a double click; its `down` comes first.
    twice: At,
    /// Another mouse button went down, or came up.
    other_down: struct { button: Button, at: At },
    other_up: Button,
    /// In lines; up is positive.
    wheel: struct { at: At, lines: i32 },

    pub const At = struct {
        x: i32,
        y: i32,
        /// Shift was down then.
        shift: bool = false,
    };

    pub const Button = enum { middle, right };
};

const max_events = 256;
const class_name = "phosphor";

handle: ?w.HWND = null,
events: [max_events]Event = undefined,
count: usize = 0,
menu_bar: ?w.HMENU = null,
closed: bool = false,
/// What was last shown, for when the system asks for it again.
last_presented: ?*Canvas = null,
/// Null: GDI copies the canvas to the window.
surface: ?Surface = null,
wheel_remainder: i32 = 0,
/// Keys held down, by system code; letters are capitals.
keys_down: [256]bool = @splat(false),
/// How to leave the full screen; null while not in it.
full_screen: ?FullScreen = null,
/// Called repeatedly while the system runs its own loop, as for a menu, a
/// system dialog, or a window being moved.
modal_callback: ?ModalCallback = null,

pub const ModalCallback = struct { context: *anyopaque, call: *const fn (context: *anyopaque) void };

/// The timer that drives `modal_callback`.
const modal_timer_id = 1;

/// `window` must not move afterward.
pub fn open(window: *Window, title: [*:0]const u8) Canvas.Error!void {
    _ = w.SetProcessDpiAwarenessContext(w.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    dark.init();
    if (!extra.registerStyled(u8, class_name, procedure, null, w.CS_DBLCLKS)) return error.WindowSystem;
    const at = w.CW_USEDEFAULT;
    window.menu_bar = menu.make();
    window.handle = w.CreateWindowExA(.{}, class_name, title, extra.main_window, at, at, at, at, null, window.menu_bar, w.GetModuleHandleA(null), null) orelse return error.WindowSystem;
    dark.window(window.handle);
    user_data.set(window.handle, window);
    _ = w.SetTimer(window.handle, modal_timer_id, timing.waiting_period, null);
    _ = w.ShowWindow(window.handle, w.SW_SHOWMAXIMIZED);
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
    var rect: w.RECT = std.mem.zeroes(w.RECT);
    if (w.IsIconic(window.handle) != 0 or w.GetClientRect(window.handle, &rect) == 0) return null;
    if (rect.right < 1 or rect.bottom < 1) return null;
    return .{ @intCast(rect.right), @intCast(rect.bottom) };
}

/// Covers the screen that the window is on, or goes back.
pub fn toggleFull(window: *Window) void {
    if (window.full_screen) |before| {
        _ = w.SetMenu(window.handle, window.menu_bar);
        before.restore(window.handle);
        window.full_screen = null;
        return;
    }
    window.full_screen = FullScreen.enter(window.handle) orelse return;
    _ = w.SetMenu(window.handle, null);
}

pub fn setTitle(window: *Window, title: [*:0]const u16) void {
    // The window procedure itself is not a wide one.
    _ = w.DefWindowProcW(window.handle, w.WM_SETTEXT, 0, @bitCast(@intFromPtr(title)));
}

/// Tells the system the smallest size of the window, with its frame.
fn setMinimumSize(window: *const Window, info: *w.MINMAXINFO) void {
    const dpi_scale = window.scale();
    var rect: w.RECT = .{ .left = 0, .top = 0, .right = @intFromFloat(layout_constants.min_width * dpi_scale), .bottom = @intFromFloat(layout_constants.min_height * dpi_scale) };
    _ = w.AdjustWindowRectExForDpi(&rect, extra.main_window, 1, .{}, w.GetDpiForWindow(window.handle));
    // The screen may be smaller.
    info.ptMinTrackSize = .{ .x = @min(rect.right - rect.left, info.ptMaxSize.x), .y = @min(rect.bottom - rect.top, info.ptMaxSize.y) };
}

/// 1 at the system's 100 percent.
pub fn scale(window: *const Window) f64 {
    return @as(f64, @floatFromInt(@max(w.GetDpiForWindow(window.handle), w.USER_DEFAULT_SCREEN_DPI / 2))) / w.USER_DEFAULT_SCREEN_DPI;
}

/// The events since the last call; valid until the next.
pub fn poll(window: *Window) []const Event {
    window.count = 0;
    var message: w.MSG = undefined;
    while (window.count < max_events - 1 and w.PeekMessageW(&message, null, 0, 0, w.PM_REMOVE) != 0) {
        // This loop needs no timer; `procedure` gets it only from other loops.
        if (message.message == w.WM_TIMER and message.hwnd == window.handle) continue;
        const root = w.GetAncestor(message.hwnd, w.GA_ROOT);
        if (Form.isDialog(root) and w.IsDialogMessageW(root, &message) != 0) continue;
        _ = w.TranslateMessage(&message);
        _ = w.DispatchMessageW(&message);
    }
    return window.events[0..window.count];
}

/// Shows what is new on the canvas. The pictures of the renderer lie over it.
/// After an error, GDI goes on.
pub fn present(window: *Window, canvas: *Canvas, changed: bool) Surface.Error!void {
    window.last_presented = canvas;
    if (window.surface) |*surface| {
        errdefer window.dropSurface();
        try surface.show(canvas, changed, null);
    } else if (changed) {
        const context = w.GetDC(window.handle);
        if (canvas.updated_boxes) |parts| for (parts) |box| blit(context, canvas, box) else blit(context, canvas, canvas.bounds());
        _ = w.ReleaseDC(window.handle, context);
    }
}

fn blit(context: ?w.HDC, canvas: *Canvas, box: Box) void {
    _ = w.BitBlt(context, box.x, box.y, box.width, box.height, canvas.context, box.x, box.y, w.SRCCOPY);
}

/// The text on the clipboard, copied to `gpa`; null if there is none.
pub fn clipboard(window: *Window, gpa: std.mem.Allocator) error{OutOfMemory}!?[]u8 {
    if (w.OpenClipboard(window.handle) == 0) return null;
    defer _ = w.CloseClipboard();
    const data = w.GetClipboardData(@backingInt(w.CF_TEXT)) orelse return null;
    const memory: isize = @bitCast(@intFromPtr(data));
    const text: [*:0]const u8 = @ptrCast(w.GlobalLock(memory) orelse return null);
    defer _ = w.GlobalUnlock(memory);
    return try gpa.dupe(u8, std.mem.span(text));
}

/// Puts text on the clipboard; if the system refuses, nothing changes.
pub fn setClipboard(window: *Window, text: []const u8) void {
    const memory = w.GlobalAlloc(w.GMEM_MOVEABLE, text.len + 1);
    if (memory == 0) return;
    const buffer: [*]u8 = @ptrCast(w.GlobalLock(memory) orelse {
        _ = w.GlobalFree(memory);
        return;
    });
    @memcpy(buffer[0..text.len], text);
    buffer[text.len] = 0;
    _ = w.GlobalUnlock(memory);
    if (w.OpenClipboard(window.handle) != 0) {
        defer _ = w.CloseClipboard();
        _ = w.EmptyClipboard();
        // From here on the system owns it.
        if (w.SetClipboardData(@backingInt(w.CF_TEXT), @ptrFromInt(@as(usize, @bitCast(memory)))) != null) return;
    }
    _ = w.GlobalFree(memory);
}

/// Shows the Edit menu at a point; the choice arrives as an event.
pub fn showEditMenu(window: *Window, at: Event.At) void {
    var point: w.POINT = .{ .x = at.x, .y = at.y };
    _ = w.ClientToScreen(window.handle, &point);
    _ = w.TrackPopupMenu(w.GetSubMenu(window.menu_bar, menu.edit_menu_index), .{}, point.x, point.y, 0, window.handle, null);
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
        @backingInt(w.VK_BACK) => .backspace,
        @backingInt(w.VK_TAB) => .tab,
        @backingInt(w.VK_RETURN) => .enter,
        @backingInt(w.VK_ESCAPE) => .escape,
        @backingInt(w.VK_PRIOR) => .page_up,
        @backingInt(w.VK_NEXT) => .page_down,
        @backingInt(w.VK_END) => .end,
        @backingInt(w.VK_HOME) => .home,
        @backingInt(w.VK_LEFT) => .left,
        @backingInt(w.VK_UP) => .up,
        @backingInt(w.VK_RIGHT) => .right,
        @backingInt(w.VK_DOWN) => .down,
        @backingInt(w.VK_DELETE) => .delete,
        else => null,
    };
}

/// Where a mouse message says the mouse is, and whether Shift is down.
fn mousePosition(wparam: usize, lparam: isize) Event.At {
    const bits: u32 = @truncate(@as(usize, @bitCast(lparam)));
    const keys: w.MODIFIERKEYS_FLAGS = @bitCast(@as(u32, @truncate(wparam)));
    return .{ .x = @as(i16, @bitCast(@as(u16, @truncate(bits)))), .y = @as(i16, @bitCast(@as(u16, @truncate(bits >> 16)))), .shift = keys.SHIFT == 1 };
}

/// A mouse button went down. The window keeps the mouse until all are up.
fn pressed(window: *Window, handle: w.HWND, event: Event) void {
    _ = w.SetCapture(handle);
    window.push(event);
}

/// A mouse button came up; `wparam` tells which are still down.
fn released(window: *Window, wparam: usize, event: Event) void {
    const keys: w.MODIFIERKEYS_FLAGS = @bitCast(@as(u32, @truncate(wparam)));
    if (keys.LBUTTON == 0 and keys.MBUTTON == 0 and keys.RBUTTON == 0) _ = w.ReleaseCapture();
    window.push(event);
}

const lines_per_notch = 3;

fn procedure(handle: w.HWND, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const window = user_data.of(Window, handle) orelse return w.DefWindowProcA(handle, id, wparam, lparam);
    if (dark.handleMessage(handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.WM_CLOSE => window.closed = true,
        w.WM_TIMER => if (window.modal_callback) |it| it.call(it.context),
        w.WM_COMMAND => window.push(.{ .menu = @fromBackingInt(@as(u16, @truncate(wparam))) }),
        w.WM_ERASEBKGND => return 1,
        w.WM_GETMINMAXINFO => window.setMinimumSize(@ptrFromInt(@as(usize, @bitCast(lparam)))),
        w.WM_PAINT => {
            var paint: w.PAINTSTRUCT = undefined;
            const context = w.BeginPaint(handle, &paint);
            if (window.surface) |*surface| surface.needs_present = true else if (window.last_presented) |canvas| blit(context, canvas, canvas.bounds());
            _ = w.EndPaint(handle, &paint);
        },
        w.WM_KEYDOWN => {
            window.keys_down[wparam & 0xff] = true;
            if (wparam == @backingInt(w.VK_F11)) window.push(.{ .full = if (w.GetKeyState(@backingInt(w.VK_SHIFT)) < 0) .theater else .dome }) else if (keyOf(wparam)) |key| window.push(if (w.GetKeyState(@backingInt(w.VK_SHIFT)) < 0 and key.moves()) .{ .mark = key } else .{ .key = key });
        },
        w.WM_SYSKEYDOWN => {
            // Left and Right step a picture, Down and Up a second. The other
            // keys with Alt are for the menu.
            const back = wparam == @backingInt(w.VK_LEFT) or wparam == @backingInt(w.VK_DOWN);
            const long = wparam == @backingInt(w.VK_UP) or wparam == @backingInt(w.VK_DOWN);
            if (!back and !long and wparam != @backingInt(w.VK_RIGHT)) return w.DefWindowProcA(handle, id, wparam, lparam);
            window.push(.{ .step = .{ .forward = !back, .long = long } });
        },
        w.WM_KEYUP => window.keys_down[wparam & 0xff] = false,
        w.WM_KILLFOCUS => {
            window.keys_down = @splat(false);
            window.push(.blur);
        },
        w.WM_MOUSEMOVE => window.push(.{ .move = mousePosition(wparam, lparam) }),
        w.WM_CHAR => switch (wparam) {
            extra.char_cut => window.push(.cut),
            extra.char_copy => window.push(.copy),
            extra.char_paste => window.push(.paste),
            extra.char_select_all => window.push(.select_all),
            32...126 => window.push(.{ .char = @intCast(wparam) }),
            else => {},
        },
        // The second press of a double click comes in place of a plain one.
        w.WM_LBUTTONDOWN => window.pressed(handle, .{ .down = mousePosition(wparam, lparam) }),
        w.WM_LBUTTONDBLCLK => {
            window.pressed(handle, .{ .down = mousePosition(wparam, lparam) });
            window.push(.{ .twice = mousePosition(wparam, lparam) });
        },
        w.WM_LBUTTONUP => window.released(wparam, .up),
        w.WM_MBUTTONDOWN, w.WM_MBUTTONDBLCLK => window.pressed(handle, .{ .other_down = .{ .button = .middle, .at = mousePosition(wparam, lparam) } }),
        w.WM_MBUTTONUP => window.released(wparam, .{ .other_up = .middle }),
        w.WM_RBUTTONDOWN, w.WM_RBUTTONDBLCLK => window.pressed(handle, .{ .other_down = .{ .button = .right, .at = mousePosition(wparam, lparam) } }),
        w.WM_RBUTTONUP => {
            window.released(wparam, .{ .other_up = .right });
            window.push(.{ .context = mousePosition(wparam, lparam) });
        },
        w.WM_MOUSEWHEEL => {
            const at = mousePosition(wparam, lparam);
            var point: w.POINT = .{ .x = at.x, .y = at.y };
            _ = w.ScreenToClient(handle, &point);
            window.wheel_remainder += @as(i16, @bitCast(@as(u16, @truncate(wparam >> 16))));
            const notches = @divTrunc(window.wheel_remainder, w.WHEEL_DELTA);
            window.wheel_remainder -= notches * w.WHEEL_DELTA;
            if (notches != 0) window.push(.{ .wheel = .{ .at = .{ .x = point.x, .y = point.y, .shift = at.shift }, .lines = notches * lines_per_notch } });
        },
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
    return 0;
}
