//! The timing of the window pictures, for `../gui/` and
//! `../gpu/Swapchain.zig`.
const std = @import("std");

/// Seconds the show advances per step while a shot is prepared.
pub const shot_step = 1.0 / 30.0;
/// Between two frames when none is drawn, as in a minimized window.
pub const undrawn_wait: std.Io.Duration = .fromMilliseconds(16);
/// Nanoseconds between two frames of the operator window.
pub const window_period = std.time.ns_per_s / 60;
/// Milliseconds between two frames while the system runs its own loop, as for
/// a menu.
pub const waiting_period = 16;
/// Nanoseconds to wait for a picture: the system may give none back for a
/// window that cannot be seen.
pub const acquire_timeout = 100 * std.time.ns_per_ms;
/// Nanoseconds the GPU must have shown the panes to be started again after an
/// error.
pub const min_uptime = 10 * std.time.ns_per_s;
/// Milliseconds in which a process ends after its window is gone.
pub const end_wait = 1000;
/// Weight of one frame in the pictures per second that are shown.
pub const rate_share = 0.05;
/// Longest time between two frames, in seconds, that the show makes up for at
/// once. After more, as when the computer slept, it runs fast to the present, in
/// steps of so many seconds, and for so many nanoseconds in each frame.
pub const longest_step = 1;
pub const catch_up_step = 0.25;
pub const catch_up_work = 10 * std.time.ns_per_ms;
/// Seconds that a frame may take before the window says that it stood still.
pub const longest_frame = 1;
/// Longest step walked in the theater, in seconds: after a stall, the visitor
/// must not run into the wall.
pub const longest_walk = 0.1;
