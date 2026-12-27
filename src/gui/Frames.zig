//! Lets the show go on in real time and shows it, a frame at a time. The
//! time that a frame took always passes in the show, so that it is where
//! the clock has it however long nothing could be drawn.
const std = @import("std");
const App = @import("App.zig");
const Renderer = @import("Renderer.zig");
const Window = @import("Window.zig");
const timing = @import("../constants/frames.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const Event = Window.Event;

const Frames = @This();

io: std.Io,
app: *App,
window: *Window,
/// Both or neither.
renderer: ?*Renderer,
chain: ?*Swapchain,
last: std.Io.Timestamp,
/// Since the last call of `takePassed`.
passed: f64 = 0,
/// Within a frame.
busy: bool = false,
/// What went wrong while the system kept the program's own loop waiting.
failed: ?anyerror = null,

pub fn init(io: std.Io, app: *App, window: *Window, renderer: ?*Renderer, chain: ?*Swapchain) Frames {
    return .{ .io = io, .app = app, .window = window, .renderer = renderer, .chain = chain, .last = std.Io.Clock.awake.now(io) };
}

/// A menu, a dialog of the system or a window being moved keeps the
/// program's own loop waiting: the window calls this meanwhile. `frames`
/// must not move from then on.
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

/// One frame, and a wait for the screen or as long.
pub fn next(frames: *Frames) !void {
    if (frames.failed) |err| return err;
    if (!try frames.step()) try frames.io.sleep(timing.undrawn_wait, .awake);
}

/// Seconds since the last call.
pub fn takePassed(frames: *Frames) f64 {
    defer frames.passed = 0;
    return frames.passed;
}

/// Hands input to the panes. When nothing plays, a show that it starts
/// begins when it is loaded.
pub fn handle(frames: *Frames, event: Event) error{OutOfMemory}!void {
    const idle = frames.app.player.playing() == 0;
    const before = std.Io.Clock.awake.now(frames.io);
    try frames.app.handle(event);
    if (idle) frames.last = frames.last.addDuration(before.durationTo(std.Io.Clock.awake.now(frames.io)));
}

/// False if nothing was shown, which then took no time.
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
    const size = window.size() orelse return false;
    if (frames.chain == null) window.shown = null;
    try app.resize(size[0], size[1], window.scale());
    if (frames.chain) |chain| return frames.renderer.?.show(app, chain, size[0], size[1]);
    _ = try app.draw();
    return window.present(&app.screen.?.canvas);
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
