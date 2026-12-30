//! A window that shows a picture, and what it needs for that: either inside
//! the operator window or on its own.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("../gui/win32/extra.zig");
const dark = @import("../gui/win32/dark.zig");
const user_data = @import("../gui/win32/user_data.zig");
const Box = @import("../gui/Box.zig");
const View = @import("../gui/View.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const WindowThread = @import("WindowThread.zig");

const PictureWindow = @This();

pub const Error = Gpu.Error || error{WindowSystem};

const class_name = "phosphor picture";

handle: ?w.HWND = null,
swapchain: ?Swapchain = null,
/// Its place in the operator window.
box: Box = .{},
/// The parts of `box` that it leaves to the operator window.
corners: ?View.Corners = null,
/// Its last known place on the screen.
screen_rect: ?w.RECT = null,
/// Gets the messages of the system first, on the thread that has the window.
message_hook: ?MessageHook = null,
/// The operator closed it; its thread says so.
closed: std.atomic.Value(bool) = .init(false),

/// `call` returns null for a message that it does not want.
pub const MessageHook = struct { context: *anyopaque, call: *const fn (context: *anyopaque, handle: w.HWND, id: u32, wparam: usize, lparam: isize) ?isize };

pub fn begin() error{WindowSystem}!void {
    _ = w.SetProcessDpiAwarenessContext(w.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    dark.begin();
    if (!extra.register(u8, class_name, procedure, null)) return error.WindowSystem;
}

/// Puts it at `box` in the operator window, which keeps the mouse and the
/// keys, and `corners` outside the circle. `window` must not move afterward.
pub fn place(window: *PictureWindow, thread: *const WindowThread, gpu: *Gpu, parent: ?w.HWND, box: Box, corners: ?View.Corners) Error!void {
    const rect: w.RECT = .{ .left = box.x, .top = box.y, .right = box.right(), .bottom = box.bottom() };
    if (window.handle == null) {
        try window.open(thread, gpu, .{ .extended = w.WS_EX_NOPARENTNOTIFY, .class = class_name, .title = "", .style = @bitCast(extra.style.visible_child | extra.style.disabled), .rect = rect, .parent = parent });
    } else if (window.box.x != box.x or window.box.y != box.y or window.box.width != box.width or window.box.height != box.height) {
        _ = w.SetWindowPos(window.handle, null, box.x, box.y, box.width, box.height, .{ .NOZORDER = 1, .NOACTIVATE = 1 });
    }
    if (!std.meta.eql(window.box, box) or !std.meta.eql(window.corners, corners)) window.setRegion(box, corners);
    window.box = box;
    window.corners = corners;
    var screen_rect: w.RECT = std.mem.zeroes(w.RECT);
    if (w.GetWindowRect(window.handle, &screen_rect) != 0) window.screen_rect = screen_rect;
}

/// Cuts `corners` out of the window, but not out of the circle in `box`. It
/// stays whole if the system refuses.
fn setRegion(window: *const PictureWindow, box: Box, corners: ?View.Corners) void {
    const cuts = corners orelse {
        _ = w.SetWindowRgn(window.handle, null, 1);
        return;
    };
    const all = w.CreateRectRgn(0, 0, box.width, box.height);
    // A little larger, for the soft edge.
    const circle = w.CreateEllipticRgn(-1, -1, box.width + 2, box.height + 2);
    defer _ = w.DeleteObject(circle);
    for (cuts) |cut| {
        const left = cut.x - box.x;
        const top = cut.y - box.y;
        const hole = w.CreateRectRgn(left, top, left + cut.width, top + cut.height);
        defer _ = w.DeleteObject(hole);
        _ = w.CombineRgn(hole, hole, circle, w.RGN_DIFF);
        _ = w.CombineRgn(all, all, hole, w.RGN_DIFF);
    }
    // The window keeps the region.
    if (w.SetWindowRgn(window.handle, all, 1) == 0) _ = w.DeleteObject(all);
}

/// Opens a separate window around that part of the screen. `window` must not
/// move afterward.
pub fn standAlone(window: *PictureWindow, thread: *const WindowThread, gpu: *Gpu, title: [*:0]const u8, inside: w.RECT, framed: bool) Error!void {
    var style: w.WINDOW_STYLE = if (framed) w.WS_OVERLAPPEDWINDOW else w.WS_POPUP;
    var rect = inside;
    if (framed) _ = w.AdjustWindowRectEx(&rect, style, 0, .{});
    style.VISIBLE = 1;
    try window.open(thread, gpu, .{ .extended = .{}, .class = class_name, .title = title, .style = style, .rect = rect, .parent = null });
    dark.window(window.handle);
}

fn open(window: *PictureWindow, thread: *const WindowThread, gpu: *Gpu, params: WindowThread.CreateParams) Error!void {
    window.closed.store(false, .monotonic);
    window.handle = thread.create(&params) orelse return error.WindowSystem;
    errdefer window.close(thread, gpu);
    user_data.set(window.handle, window);
    window.swapchain = try .init(gpu, w.GetModuleHandleA(null), window.handle, .drawings);
}

pub fn close(window: *PictureWindow, thread: *const WindowThread, gpu: *Gpu) void {
    if (window.swapchain) |*swapchain| swapchain.deinit(gpu);
    window.swapchain = null;
    const handle = window.handle orelse return;
    user_data.clear(handle);
    thread.destroy(handle);
    window.handle = null;
    window.box = .{};
    window.corners = null;
}

/// Width and height; null if nothing is visible.
pub fn size(window: *const PictureWindow) ?[2]u32 {
    var rect: w.RECT = std.mem.zeroes(w.RECT);
    if (window.handle == null or w.IsIconic(window.handle) != 0 or w.GetClientRect(window.handle, &rect) == 0) return null;
    if (rect.right < 1 or rect.bottom < 1) return null;
    return .{ @intCast(rect.right), @intCast(rect.bottom) };
}

fn procedure(handle: w.HWND, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const window = user_data.of(PictureWindow, handle) orelse return w.DefWindowProcA(handle, id, wparam, lparam);
    if (window.message_hook) |taker| if (taker.call(taker.context, handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.WM_CLOSE => window.closed.store(true, .monotonic),
        w.WM_ERASEBKGND => return 1,
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
    return 0;
}
