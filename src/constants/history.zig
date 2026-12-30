//! Stepping a paused show backward and forward, for `../show/History.zig`
//! and the step buttons of the window. Times are in seconds of operator
//! time.

/// Between two snapshots of the last `recent` seconds.
pub const spacing = 2;
pub const recent = 60;
/// Between two older snapshots.
pub const old_spacing = 30;
/// Most bytes of all snapshots after the first, which always stays.
pub const snapshot_bytes = 256 << 20;
/// The step with Shift.
pub const long_step = 1;
/// How long a step button is held before it repeats, and between repeats.
pub const repeat_delay = 0.4;
pub const repeat_period = 1.0 / 15.0;
