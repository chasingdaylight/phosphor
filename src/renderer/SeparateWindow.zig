//! A picture in a window beside the operator window. It can be moved, sized,
//! and made to fill a screen, and it draws the same moment of the show. The
//! theater there has a visitor of its own, who obeys this window only.
//!
//! The system calls `take` on the thread that has the windows; the rest is
//! for the one that draws.
const std = @import("std");
const w = @import("win32").everything;
const FullScreen = @import("../gui/win32/FullScreen.zig");
const screens = @import("../gui/win32/screens.zig");
const share = @import("../constants/separate_window.zig");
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
last: ?w.WINDOWPLACEMENT = null,
/// How to leave the full screen; null while not in it. Only for the thread
/// that has the windows while it is open.
before: ?FullScreen = null,
full: std.atomic.Value(bool) = .init(false),
/// Guards what follows.
lock: std.Io.Mutex = .init,
events: [64]Event = undefined,
count: usize = 0,
/// Keys held down, by system code.
held: [256]bool = @splat(false),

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
    it.count = 0;
    it.held = @splat(false);
    it.steering = .{};
    it.picture_window.taker = .{ .context = it, .call = take };
    const title = switch (it.picture) {
        .dome => "Phosphor dome master (F11 fills the screen)",
        .audience => "Phosphor theater (drag to look, click a seat, F11 fills the screen)",
    };
    try it.picture_window.standAlone(thread, gpu, title, it.firstPlace(others), true);
    const handle = it.picture_window.handle;
    if (it.last) |*placement| _ = w.SetWindowPlacement(handle, placement);
    // In front of the operator window, which keeps the keys.
    for ([_]?w.HWND{ w.HWND_TOPMOST, w.HWND_NOTOPMOST }) |after| _ = w.SetWindowPos(handle, after, 0, 0, 0, 0, .{ .NOSIZE = 1, .NOMOVE = 1, .NOACTIVATE = 1 });
}

/// In the middle of a free screen; without one, to the right on the screen
/// of the first of the `others`.
fn firstPlace(it: *const SeparateWindow, others: []const ?w.HWND) w.RECT {
    const free = screens.without(others);
    const info = free orelse screens.of(others[0]) orelse return .{ .left = 0, .top = 0, .right = share.unknown_side, .bottom = share.unknown_side };
    const work = info.rcWork;
    const high: i32 = @intFromFloat(@as(f64, @floatFromInt(work.bottom - work.top)) * share.height_share);
    const wide = switch (it.picture) {
        .dome => high,
        .audience => @min(@divTrunc(high * share.aspect[0], share.aspect[1]), work.right - work.left),
    };
    const rest = work.right - work.left - wide;
    const left = work.left + if (free == null) @divTrunc(rest * 9, 10) else @divTrunc(rest, 2);
    const top = work.top + @divTrunc(work.bottom - work.top - high, 2);
    return .{ .left = left, .top = top, .right = left + wide, .bottom = top + high };
}

pub fn close(it: *SeparateWindow, thread: *const WindowThread, gpu: *Gpu) void {
    const placement = FullScreen.placementOf(it.picture_window.handle);
    it.picture_window.close(thread, gpu);
    // Its messages have ended.
    if (it.before) |before| it.last = before.placement else if (placement) |now| it.last = now;
    it.before = null;
    it.full.store(false, .monotonic);
}

/// Moves the visitor as the input says. `seconds` have passed since the last
/// call.
pub fn steer(it: *SeparateWindow, seconds: f64) void {
    if (it.picture != .audience) return;
    var events: [64]Event = undefined;
    it.lock.lockUncancelable(it.io);
    const count = it.count;
    @memcpy(events[0..count], it.events[0..count]);
    it.count = 0;
    const held = it.held;
    it.lock.unlock(it.io);
    const size = it.picture_window.size() orelse return;
    const width: i32, const height: i32 = .{ @intCast(size[0]), @intCast(size[1]) };
    for (events[0..count]) |event| switch (event) {
        .press => |at| it.steering.press(at[0], at[1]),
        .move => |to| it.steering.move(&it.theater, to[0], to[1], height),
        .release => it.steering.release(&it.theater, width, height),
        .wheel => |turn| it.theater.zoom(@as(f64, @floatFromInt(turn)) / w.WHEEL_DELTA * share.zoom_steps),
        .reset => it.theater.reset(),
    };
    Steering.walk(&it.theater, &held, seconds);
}

fn push(it: *SeparateWindow, event: Event) void {
    it.lock.lockUncancelable(it.io);
    defer it.lock.unlock(it.io);
    // Only the last of several moves matters.
    if (event == .move and it.count > 0 and it.events[it.count - 1] == .move) it.count -= 1;
    if (it.count == it.events.len) return;
    it.events[it.count] = event;
    it.count += 1;
}

fn hold(it: *SeparateWindow, code: ?usize, down: bool) void {
    it.lock.lockUncancelable(it.io);
    defer it.lock.unlock(it.io);
    if (code) |key| it.held[key & 0xff] = down else it.held = @splat(false);
}

fn toggleFull(it: *SeparateWindow, handle: w.HWND) void {
    if (it.before) |before| {
        before.leave(handle);
        it.before = null;
    } else it.before = .enter(handle);
    it.full.store(it.before != null, .monotonic);
}

/// Null for a message that is not for it.
fn take(context: *anyopaque, handle: w.HWND, id: u32, wparam: usize, lparam: isize) ?isize {
    const it: *SeparateWindow = @ptrCast(@alignCast(context));
    const at = w.pointFromLparam(lparam);
    switch (id) {
        w.WM_KEYDOWN => switch (wparam) {
            @backingInt(w.VK_F11) => it.toggleFull(handle),
            @backingInt(w.VK_ESCAPE) => if (it.before != null) it.toggleFull(handle),
            @backingInt(w.VK_BACK) => it.push(.reset),
            else => it.hold(wparam, true),
        },
        w.WM_KEYUP => it.hold(wparam, false),
        w.WM_KILLFOCUS => it.hold(null, false),
        w.WM_LBUTTONDOWN => {
            _ = w.SetCapture(handle);
            it.push(.{ .press = .{ at.x, at.y } });
        },
        w.WM_MOUSEMOVE => it.push(.{ .move = .{ at.x, at.y } }),
        w.WM_LBUTTONUP => {
            _ = w.ReleaseCapture();
            it.push(.release);
        },
        w.WM_MOUSEWHEEL => it.push(.{ .wheel = @as(i16, @bitCast(w.hiword(wparam))) }),
        // It came to a screen of another scale, and the system says where to
        // be there.
        w.WM_DPICHANGED => if (it.before == null) {
            const rect: *const w.RECT = @ptrFromInt(@as(usize, @bitCast(lparam)));
            _ = w.SetWindowPos(handle, null, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, .{ .NOZORDER = 1, .NOACTIVATE = 1 });
        },
        else => return null,
    }
    return 0;
}
