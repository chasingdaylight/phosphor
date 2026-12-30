//! Ends each frame of the window loop: after a steady time, or at once when a
//! key or a click comes in, so that it shows without waiting for the screen.
const w = @import("win32").everything;
const std = @import("std");
const period = @import("../constants/frames.zig").window_period;

const FrameLimiter = @This();

/// To set the timer, which zigwin32 has under the name for events, and to
/// wait for it.
const access: u32 = @bitCast(w.SYNCHRONIZATION_ACCESS_RIGHTS{ .EVENT_MODIFY_STATE = 1, .SYNCHRONIZATION_SYNCHRONIZE = 1 });
/// Posted messages are menu commands, for example.
const wake_events: w.QUEUE_STATUS_FLAGS = .{ .KEY = 1, .MOUSEBUTTON = 1, .POSTMESSAGE = 1 };

/// Null if the system refuses; then nothing waits.
timer: ?w.HANDLE = null,
next_frame: i96 = 0,

pub fn init() FrameLimiter {
    // Good to under a millisecond, not the usual 16.
    return .{ .timer = w.CreateWaitableTimerExW(null, null, w.CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, access) };
}

pub fn deinit(pace: *FrameLimiter) void {
    if (pace.timer) |timer| _ = w.CloseHandle(timer);
    pace.timer = null;
}

/// `now` is in nanoseconds. False if it did not wait.
pub fn wait(pace: *FrameLimiter, now: i96) bool {
    // Input ends a frame early but does not move the ones after it. After a
    // delay, they start over from now.
    if (pace.next_frame <= now) pace.next_frame = if (now - pace.next_frame < period) pace.next_frame + period else now + period;
    // Negative: from now, in units of 100 nanoseconds.
    const due_time: w.LARGE_INTEGER = .{ .QuadPart = @intCast(@min(-1, @divTrunc(now - pace.next_frame, 100))) };
    if (pace.timer == null or w.SetWaitableTimer(pace.timer, &due_time, 0, null, null, 0) == 0) return false;
    // Input that was there before the wait counts too.
    return w.MsgWaitForMultipleObjectsEx(1, &.{pace.timer}, w.INFINITE, wake_events, w.MWMO_INPUTAVAILABLE) != @backingInt(w.WAIT_FAILED);
}
