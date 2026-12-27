//! Ends each frame of the window loop: after a steady time, or at once when a
//! key or a click comes in, so that it shows without waiting for the screen.
const w = @import("win32/constants.zig");
const std = @import("std");
const period = @import("../constants/frames.zig").window_period;

const Pace = @This();

/// Null if the system refuses; then nothing waits.
timer: w.Handle = null,
due: i96 = 0,

pub fn init() Pace {
    return .{ .timer = w.CreateWaitableTimerExW(null, null, w.exact_timer, w.timer_access) };
}

pub fn deinit(pace: *Pace) void {
    if (pace.timer) |timer| _ = w.CloseHandle(timer);
    pace.timer = null;
}

/// `now` is in nanoseconds. False if it did not wait.
pub fn wait(pace: *Pace, now: i96) bool {
    // Input ends a frame early but does not move the ones after it. After a
    // delay, they start over from now.
    if (pace.due <= now) pace.due = if (now - pace.due < period) pace.due + period else now + period;
    // Negative: from now, in units of 100 nanoseconds.
    const left: i64 = @intCast(@min(-1, @divTrunc(now - pace.due, 100)));
    if (pace.timer == null or w.SetWaitableTimer(pace.timer, &left, 0, null, null, 0) == 0) return false;
    return w.MsgWaitForMultipleObjectsEx(1, &.{pace.timer}, w.forever, w.waking_input, w.also_waiting_input) != w.wait_failed;
}
