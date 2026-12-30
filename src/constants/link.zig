//! The link between the window and the renderer process, for `../link/`,
//! `../renderer/`, and `../gui/Link.zig`.
const std = @import("std");

/// Identifies the shared memory and its owner. There is one renderer per
/// name.
pub const name = "Phosphor renderer";
/// Comes first in the shared memory, in every version.
pub const magic: u64 = 0x6b6e_694c_726f_6850;

/// Bytes of the parts of the shared memory. Only used parts take memory,
/// except for the rings.
pub const sizes = struct {
    /// Eight bytes for each model or animation.
    pub const table = 1 << 20;
    /// For each of the two rings.
    pub const ring = 1 << 24;
    pub const store = 1 << 32;
};

/// Nanoseconds the renderer is behind the window, so that what the window
/// sends arrives before it is due.
pub const lag = 50 * std.time.ns_per_ms;
/// How many of the last times told are kept: more than are told in `lag`.
pub const tick_capacity = 64;
/// Seconds of the show. Anything later than `late_tolerance` is late, and a stage ahead
/// by more than `max_lead` is set right.
pub const late_tolerance = 0.001;
pub const max_lead = 0.1;

/// Seconds the renderer may take to begin, to answer a new window, and to go
/// when told to.
pub const timeouts = struct {
    pub const begin = 20;
    pub const reply = 3;
    pub const exit = 2;
    /// Without a picture for so long, it counts as stuck.
    pub const picture = 2;
};
/// Seconds it must have run to be restarted automatically.
pub const min_uptime = 10;
/// Nanoseconds between two pictures after which the renderer stood still, as while
/// the computer slept, unless the window has gone on.
pub const stall_threshold = 2 * std.time.ns_per_s;
/// Between two checks whether the other side has answered.
pub const poll_interval: std.Io.Duration = .fromMilliseconds(5);
