//! The timing of the window's pictures, for `../gui/` and
//! `../gpu/Swapchain.zig`.
const std = @import("std");

/// Seconds that the show goes on by at a time while a shot is prepared.
pub const shot_step = 1.0 / 30.0;
/// Between two frames when none is drawn, as of a minimized window.
pub const undrawn_wait: std.Io.Duration = .fromMilliseconds(16);
/// Milliseconds between two frames while the system runs a loop of its own,
/// as for a menu.
pub const waiting_period = 16;
/// Nanoseconds that a picture is waited for: of a window that cannot be seen
/// the system may give none back.
pub const patience = 100 * std.time.ns_per_ms;
/// How much a frame counts in the pictures per second that are shown.
pub const rate_share = 0.05;
/// Longest step, in seconds, that is walked in the theater: after a stall the
/// visitor is not to run into the wall.
pub const longest_walk = 0.1;
