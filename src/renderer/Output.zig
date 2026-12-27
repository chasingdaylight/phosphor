//! A window that shows a picture, and what it needs for that: either inside
//! the operator window or on its own.
const std = @import("std");
const w = @import("../gui/win32/constants.zig");
const user_data = @import("../gui/win32/user_data.zig");
const Box = @import("../gui/Box.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const WindowThread = @import("WindowThread.zig");

const Output = @This();

pub const Error = Gpu.Error || error{WindowSystem};

const class_name = "phosphor picture";

handle: w.Handle = null,
chain: ?Swapchain = null,
/// Its place in the operator window.
box: Box = .{},
/// Its last known place on the screen.
last: ?w.Rect = null,
/// The operator closed it; its thread says so.
closed: std.atomic.Value(bool) = .init(false),

pub fn begin() error{WindowSystem}!void {
    _ = w.SetProcessDpiAwarenessContext(w.dpi_per_monitor);
    const instance = w.GetModuleHandleA(null);
    const class: w.Class = .{ .procedure = procedure, .instance = instance, .icon = w.LoadIconA(instance, w.program_icon), .cursor = w.LoadCursorA(null, w.arrow), .name = class_name };
    if (w.RegisterClassExA(&class) == 0) return error.WindowSystem;
}

/// Puts it at `box` in the operator window, which keeps the mouse and the
/// keys. `output` must not move afterward.
pub fn place(output: *Output, windows: *const WindowThread, gpu: *Gpu, parent: w.Handle, box: Box) Error!void {
    const rect: w.Rect = .{ .left = box.x, .top = box.y, .right = box.right(), .bottom = box.bottom() };
    if (output.handle == null) {
        try output.open(windows, gpu, .{ .extended = w.quiet_child, .class = class_name, .title = "", .style = w.control.visible_child | w.control.disabled, .rect = rect, .parent = parent });
    } else if (output.box.x != box.x or output.box.y != box.y or output.box.width != box.width or output.box.height != box.height) {
        _ = w.SetWindowPos(output.handle, null, box.x, box.y, box.width, box.height, w.keep_order | w.keep_focus);
    }
    output.box = box;
    var seen: w.Rect = .{};
    if (w.GetWindowRect(output.handle, &seen) != 0) output.last = seen;
}

/// Opens a separate window around that part of the screen. `output` must not
/// move afterward.
pub fn standAlone(output: *Output, windows: *const WindowThread, gpu: *Gpu, title: [*:0]const u8, inside: w.Rect, framed: bool) Error!void {
    const style: u32 = if (framed) w.overlapped_window else w.popup;
    var rect = inside;
    if (framed) _ = w.AdjustWindowRectEx(&rect, style, 0, 0);
    try output.open(windows, gpu, .{ .extended = 0, .class = class_name, .title = title, .style = style | w.shown, .rect = rect, .parent = null });
}

fn open(output: *Output, windows: *const WindowThread, gpu: *Gpu, wish: WindowThread.Wish) Error!void {
    output.closed.store(false, .monotonic);
    output.handle = windows.create(&wish) orelse return error.WindowSystem;
    errdefer output.close(windows, gpu);
    user_data.set(output.handle, output);
    output.chain = try .init(gpu, w.GetModuleHandleA(null), output.handle, .drawings);
}

pub fn close(output: *Output, windows: *const WindowThread, gpu: *Gpu) void {
    if (output.chain) |*chain| chain.deinit(gpu);
    output.chain = null;
    const handle = output.handle orelse return;
    user_data.clear(handle);
    windows.destroy(handle);
    output.handle = null;
}

/// Width and height; null if nothing is visible.
pub fn size(output: *const Output) ?[2]u32 {
    var rect: w.Rect = .{};
    if (output.handle == null or w.IsIconic(output.handle) != 0 or w.GetClientRect(output.handle, &rect) == 0) return null;
    if (rect.right < 1 or rect.bottom < 1) return null;
    return .{ @intCast(rect.right), @intCast(rect.bottom) };
}

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const output = user_data.of(Output, handle) orelse return w.DefWindowProcA(handle, id, wparam, lparam);
    switch (id) {
        w.wm.close => output.closed.store(true, .monotonic),
        w.wm.erase_background => return 1,
        else => return w.DefWindowProcA(handle, id, wparam, lparam),
    }
    return 0;
}
