//! A picture in a window beside the operator window. It can be moved, sized,
//! and made to fill a screen, and it draws the same moment of the show. The
//! theater there has a visitor of its own, who obeys this window only.
//!
//! The system calls `handleMessage` on the thread that has the windows; the rest is
//! for the one that draws.
const std = @import("std");
const w = @import("win32").everything;
const FullScreen = @import("../gui/win32/FullScreen.zig");
const screens = @import("../gui/win32/screens.zig");
const separate_window_constants = @import("../constants/separate_window.zig");
const Picture = @import("../gui/View.zig").Picture;
const Gpu = @import("../gpu/Gpu.zig");
const Steering = @import("../theater/Steering.zig");
const Theater = @import("../theater/Theater.zig");
const PictureWindow = @import("PictureWindow.zig");
const WindowThread = @import("WindowThread.zig");

const SeparateWindow = @This();

/// Input for the theater. Points are in pixels.
const Event = union(enum) { press: [2]i32, move: [2]i32, release, wheel: i32, reset };

io: std.Io,
picture: Picture,
picture_window: PictureWindow = .{},
theater: Theater,
steering: Steering = .{},
/// Where it was when it closed, to open it there again.
last_placement: ?w.WINDOWPLACEMENT = null,
/// How to leave the full screen; null while not in it. Only for the thread
/// that has the windows while it is open.
full_screen: ?FullScreen = null,
is_full_screen: std.atomic.Value(bool) = .init(false),
/// Guards what follows.
lock: std.Io.Mutex = .init,
events: [64]Event = undefined,
event_count: usize = 0,
/// Keys held down, by system code.
keys_down: [256]bool = @splat(false),

pub fn isOpen(it: *const SeparateWindow) bool {
    return it.picture_window.handle != null;
}

/// Whether the operator closed it; then call `close`.
pub fn isClosed(it: *const SeparateWindow) bool {
    return it.isOpen() and it.picture_window.closed.load(.monotonic);
}

/// Opens it on a screen without any of the `others`, if there is one. `it`
/// must not move until `close`.
pub fn open(it: *SeparateWindow, thread: *const WindowThread, gpu: *Gpu, others: []const ?w.HWND) PictureWindow.Error!void {
    it.event_count = 0;
    it.keys_down = @splat(false);
    it.steering = .{};
    it.picture_window.message_hook = .{ .context = it, .call = handleMessage };
    const title = switch (it.picture) {
        .dome => "Phosphor dome master (F11 fills the screen)",
        .theater => "Phosphor theater (drag to look, click a seat, F11 fills the screen)",
    };
    try it.picture_window.standAlone(thread, gpu, title, it.initialRect(others), true);
    const handle = it.picture_window.handle;
    if (it.last_placement) |*placement| _ = w.SetWindowPlacement(handle, placement);
    // In front of the operator window, which keeps the keys.
    for ([_]?w.HWND{ w.HWND_TOPMOST, w.HWND_NOTOPMOST }) |after| _ = w.SetWindowPos(handle, after, 0, 0, 0, 0, .{ .NOSIZE = 1, .NOMOVE = 1, .NOACTIVATE = 1 });
}

/// In the middle of a free screen; without one, to the right on the screen
/// of the first of the `others`.
fn initialRect(it: *const SeparateWindow, others: []const ?w.HWND) w.RECT {
    const free = screens.unusedScreen(others);
    const info = free orelse screens.of(others[0]) orelse return .{ .left = 0, .top = 0, .right = separate_window_constants.unknown_side, .bottom = separate_window_constants.unknown_side };
    const work = info.rcWork;
    const height: i32 = @intFromFloat(@as(f64, @floatFromInt(work.bottom - work.top)) * separate_window_constants.height_share);
    const width = switch (it.picture) {
        .dome => height,
        .theater => @min(@divTrunc(height * separate_window_constants.aspect[0], separate_window_constants.aspect[1]), work.right - work.left),
    };
    const rest = work.right - work.left - width;
    const left = work.left + if (free == null) @divTrunc(rest * 9, 10) else @divTrunc(rest, 2);
    const top = work.top + @divTrunc(work.bottom - work.top - height, 2);
    return .{ .left = left, .top = top, .right = left + width, .bottom = top + height };
}

pub fn close(it: *SeparateWindow, thread: *const WindowThread, gpu: *Gpu) void {
    const placement = FullScreen.placementOf(it.picture_window.handle);
    it.picture_window.close(thread, gpu);
    // Its messages have ended.
    if (it.full_screen) |full_screen| it.last_placement = full_screen.placement else if (placement) |now| it.last_placement = now;
    it.full_screen = null;
    it.is_full_screen.store(false, .monotonic);
}

/// Moves the visitor as the input says. `seconds` have passed since the last
/// call.
pub fn steer(it: *SeparateWindow, seconds: f64) void {
    if (it.picture != .theater) return;
    var events: [64]Event = undefined;
    it.lock.lockUncancelable(it.io);
    const event_count = it.event_count;
    @memcpy(events[0..event_count], it.events[0..event_count]);
    it.event_count = 0;
    const keys_down = it.keys_down;
    it.lock.unlock(it.io);
    const size = it.picture_window.size() orelse return;
    const width: i32, const height: i32 = .{ @intCast(size[0]), @intCast(size[1]) };
    for (events[0..event_count]) |event| switch (event) {
        .press => |at| it.steering.press(at[0], at[1]),
        .move => |to| it.steering.move(&it.theater, to[0], to[1], height),
        .release => it.steering.release(&it.theater, width, height),
        .wheel => |turn| it.theater.zoom(@as(f64, @floatFromInt(turn)) / w.WHEEL_DELTA * separate_window_constants.zoom_steps),
        .reset => it.theater.reset(),
    };
    Steering.walk(&it.theater, &keys_down, seconds);
}

fn queueEvent(it: *SeparateWindow, event: Event) void {
    it.lock.lockUncancelable(it.io);
    defer it.lock.unlock(it.io);
    // Only the last of several moves matters.
    if (event == .move and it.event_count > 0 and it.events[it.event_count - 1] == .move) it.event_count -= 1;
    if (it.event_count == it.events.len) return;
    it.events[it.event_count] = event;
    it.event_count += 1;
}

fn setKeyDown(it: *SeparateWindow, code: ?usize, down: bool) void {
    it.lock.lockUncancelable(it.io);
    defer it.lock.unlock(it.io);
    if (code) |key| it.keys_down[key & 0xff] = down else it.keys_down = @splat(false);
}

fn toggleFullScreen(it: *SeparateWindow, handle: w.HWND) void {
    if (it.full_screen) |full_screen| {
        full_screen.restore(handle);
        it.full_screen = null;
    } else it.full_screen = .enter(handle);
    it.is_full_screen.store(it.full_screen != null, .monotonic);
}

/// Null for a message that is not for it.
fn handleMessage(context: *anyopaque, handle: w.HWND, id: u32, wparam: usize, lparam: isize) ?isize {
    const it: *SeparateWindow = @ptrCast(@alignCast(context));
    const at = w.pointFromLparam(lparam);
    switch (id) {
        w.WM_KEYDOWN => switch (wparam) {
            @backingInt(w.VK_F11) => it.toggleFullScreen(handle),
            @backingInt(w.VK_ESCAPE) => if (it.full_screen != null) it.toggleFullScreen(handle),
            @backingInt(w.VK_BACK) => it.queueEvent(.reset),
            else => it.setKeyDown(wparam, true),
        },
        w.WM_KEYUP => it.setKeyDown(wparam, false),
        w.WM_KILLFOCUS => it.setKeyDown(null, false),
        w.WM_LBUTTONDOWN => {
            _ = w.SetCapture(handle);
            it.queueEvent(.{ .press = .{ at.x, at.y } });
        },
        w.WM_MOUSEMOVE => it.queueEvent(.{ .move = .{ at.x, at.y } }),
        w.WM_LBUTTONUP => {
            _ = w.ReleaseCapture();
            it.queueEvent(.release);
        },
        w.WM_MOUSEWHEEL => it.queueEvent(.{ .wheel = @as(i16, @bitCast(w.hiword(wparam))) }),
        // It came to a screen of another scale, and the system says where to
        // be there.
        w.WM_DPICHANGED => if (it.full_screen == null) {
            const rect: *const w.RECT = @ptrFromInt(@as(usize, @bitCast(lparam)));
            _ = w.SetWindowPos(handle, null, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, .{ .NOZORDER = 1, .NOACTIVATE = 1 });
        },
        else => return null,
    }
    return 0;
}
