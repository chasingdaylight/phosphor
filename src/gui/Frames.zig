//! Advances the show in real time and draws it, frame by frame. The show
//! always advances by the time a frame took, so it keeps up with the clock
//! when nothing could be drawn for a while. After a long gap,
//! as when the computer slept, `CatchUp.zig` takes it to the present.
const std = @import("std");
const App = @import("App.zig");
const CatchUp = @import("CatchUp.zig");
const Link = @import("Link.zig");
const FrameLimiter = @import("FrameLimiter.zig");
const FrameTimer = @import("FrameTimer.zig");
const Surface = @import("Surface.zig");
const Window = @import("Window.zig");
const timing = @import("../constants/frames.zig");
const Steering = @import("../theater/Steering.zig");
const Event = Window.Event;

const Frames = @This();

io: std.Io,
app: *App,
window: *Window,
/// Null if this window draws the dome.
link: ?*Link,
last_frame: std.Io.Timestamp,
pace: FrameLimiter,
/// Since the last call of `takeElapsed`.
elapsed: f64 = 0,
/// A frame is in progress.
busy: bool = false,
/// When the GPU last failed to show the panes.
last_gpu_failure: ?std.Io.Timestamp = null,
/// An error from while the system blocked the main loop of the program.
pending_error: ?anyerror = null,

pub fn init(io: std.Io, app: *App, window: *Window, link: ?*Link) Frames {
    return .{ .io = io, .app = app, .window = window, .link = link, .pace = .init(), .last_frame = std.Io.Clock.awake.now(io) };
}

pub fn deinit(frames: *Frames) void {
    frames.pace.deinit();
}

/// Lets the window draw frames while a menu, a system dialog, or a window
/// being moved blocks the main loop of the program. `frames` must not move
/// from then on.
pub fn enableModalDrawing(frames: *Frames) void {
    frames.window.modal_callback = .{ .context = frames, .call = drawDuringModalLoop };
}

fn drawDuringModalLoop(context: *anyopaque) void {
    const frames: *Frames = @ptrCast(@alignCast(context));
    if (frames.busy or frames.pending_error != null) return;
    _ = frames.step() catch |err| {
        frames.pending_error = err;
    };
}

/// Runs one frame and waits until the next is due, or for input.
pub fn next(frames: *Frames) !void {
    if (frames.pending_error) |err| return err;
    if (!try frames.step()) try frames.io.sleep(timing.undrawn_wait, .awake);
}

/// Seconds since the last call.
pub fn takeElapsed(frames: *Frames) f64 {
    defer frames.elapsed = 0;
    return frames.elapsed;
}

/// Hands input to the panes. If nothing was playing, a show it starts begins
/// once loaded.
pub fn handle(frames: *Frames, event: Event) error{OutOfMemory}!void {
    const idle = frames.app.player.playingCount() == 0;
    const before = std.Io.Clock.awake.now(frames.io);
    try frames.app.handle(event);
    if (idle) frames.last_frame = frames.last_frame.addDuration(before.durationTo(std.Io.Clock.awake.now(frames.io)));
}

/// False if nothing was shown, so there was no wait.
fn step(frames: *Frames) !bool {
    frames.busy = true;
    defer frames.busy = false;
    const app, const window = .{ frames.app, frames.window };
    const now = std.Io.Clock.awake.now(frames.io);
    const seconds = @as(f64, @floatFromInt(frames.last_frame.durationTo(now).toNanoseconds())) / std.time.ns_per_s;
    frames.last_frame = now;
    frames.elapsed += seconds;
    if (seconds > 0) app.rate += (1 / seconds - app.rate) * timing.rate_share;
    if (app.walking) Steering.walk(&app.theater, &window.keys_down, seconds);
    var stall: FrameTimer = .begin(frames.io, now);
    try CatchUp.advance(app, seconds);
    stall.endPart(.show);
    const size = window.size() orelse {
        if (frames.link) |link| try link.update(app, now);
        return false;
    };
    window.last_presented = null;
    try app.resize(size[0], size[1], window.scale());
    stall.endPart(.drawing);
    if (frames.link) |link| {
        try link.update(app, now);
    }
    stall.endPart(.renderer);
    const changed = try app.draw() != null;
    stall.endPart(.drawing);
    window.present(&app.screen.?.canvas, changed) catch |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        try frames.recoverGpu(err);
    };
    stall.endPart(.showing);
    if (try stall.report(app.console.arena.allocator())) |message| try app.console.appendOutput(.problem, message);
    return frames.pace.wait(std.Io.Clock.awake.now(frames.io).toNanoseconds());
}

/// The GPU failed, as after a reset of its driver: starts over with it, unless
/// it failed just before.
fn recoverGpu(frames: *Frames, err: Surface.Error) error{OutOfMemory}!void {
    const console = &frames.app.console;
    const arena = console.arena.allocator();
    const retry_gpu = if (frames.last_gpu_failure) |time| time.durationTo(frames.last_frame).toNanoseconds() > timing.min_uptime else true;
    frames.last_gpu_failure = frames.last_frame;
    // Everything must be shown anew.
    frames.app.panes_need_redraw = true;
    if (retry_gpu) if (frames.window.useGpu()) {
        return console.appendOutput(.problem, try arena.print("The GPU failed to show the panes ({t}), and was started again.", .{err}));
    } else |_| {};
    try console.appendOutput(.problem, try arena.print("The GPU no longer shows the panes ({t}): they may lag.", .{err}));
}
