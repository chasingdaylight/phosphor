//! Advances the show in real time and draws it, frame by frame. The show
//! always advances by the time a frame took, so it keeps up with the clock
//! however long nothing could be drawn.
const std = @import("std");
const App = @import("App.zig");
const Link = @import("Link.zig");
const Window = @import("Window.zig");
const timing = @import("../constants/frames.zig");
const Event = Window.Event;

const Frames = @This();

io: std.Io,
app: *App,
window: *Window,
/// Null if this window draws the dome.
link: ?*Link,
last: std.Io.Timestamp,
/// Since the last call of `takePassed`.
passed: f64 = 0,
/// A frame is in progress.
busy: bool = false,
/// An error from while the system blocked the main loop of the program.
failed: ?anyerror = null,

pub fn init(io: std.Io, app: *App, window: *Window, link: ?*Link) Frames {
    return .{ .io = io, .app = app, .window = window, .link = link, .last = std.Io.Clock.awake.now(io) };
}

/// Lets the window draw frames while a menu, a system dialog, or a window
/// being moved blocks the main loop of the program. `frames` must not move
/// from then on.
pub fn goOnWaiting(frames: *Frames) void {
    frames.window.waiting = .{ .context = frames, .call = whileWaiting };
}

fn whileWaiting(context: *anyopaque) void {
    const frames: *Frames = @ptrCast(@alignCast(context));
    if (frames.busy or frames.failed != null) return;
    _ = frames.step() catch |err| {
        frames.failed = err;
    };
}

/// Runs one frame and waits for the screen, or about as long.
pub fn next(frames: *Frames) !void {
    if (frames.failed) |err| return err;
    if (!try frames.step()) try frames.io.sleep(timing.undrawn_wait, .awake);
}

/// Seconds since the last call.
pub fn takePassed(frames: *Frames) f64 {
    defer frames.passed = 0;
    return frames.passed;
}

/// Hands input to the panes. If nothing was playing, a show it starts begins
/// once loaded.
pub fn handle(frames: *Frames, event: Event) error{OutOfMemory}!void {
    const idle = frames.app.player.playing() == 0;
    const before = std.Io.Clock.awake.now(frames.io);
    try frames.app.handle(event);
    if (idle) frames.last = frames.last.addDuration(before.durationTo(std.Io.Clock.awake.now(frames.io)));
}

/// False if nothing was shown, so there was no wait for the screen.
fn step(frames: *Frames) !bool {
    frames.busy = true;
    defer frames.busy = false;
    const app, const window = .{ frames.app, frames.window };
    const now = std.Io.Clock.awake.now(frames.io);
    const seconds = @as(f64, @floatFromInt(frames.last.durationTo(now).toNanoseconds())) / std.time.ns_per_s;
    frames.last = now;
    frames.passed += seconds;
    if (seconds > 0) app.rate += (1 / seconds - app.rate) * timing.rate_share;
    if (app.walking) walk(app, window, @min(seconds, timing.longest_walk));
    try app.advance(seconds);
    const size = window.size() orelse {
        if (frames.link) |link| try link.update(app, now);
        return false;
    };
    window.shown = null;
    try app.resize(size[0], size[1], window.scale());
    if (frames.link) |link| {
        try link.update(app, now);
    }
    const changed = try app.draw() != null;
    return window.present(&app.screen.?.canvas, changed);
}

fn walk(app: *App, window: *const Window, seconds: f64) void {
    const held = &window.held;
    const axis = struct {
        fn of(more: bool, less: bool) f64 {
            return @as(f64, @floatFromInt(@intFromBool(more))) - @as(f64, @floatFromInt(@intFromBool(less)));
        }
    }.of;
    app.theater.walk(seconds, axis(held['W'], held['S']), axis(held['D'], held['A']), axis(held['E'], held['Q']));
}
