//! The path of a `tour`, for `../show/Tour.zig`. Our own guesses, tuned so
//! that rides stay above the rails and inside the tunnels of old shows.

/// Length of a Bezier handle, as a part of the piece it shapes.
pub const handle = 1.0 / 3.0;
/// The most, as a part of the piece on the other side of the place: a long
/// piece beside a short one would bulge.
pub const most_handle = 0.5;
/// Limit of a speed relative to the mean speeds around it, so that nothing
/// moves backward.
pub const most_speed = 3;
/// Length between two stops at the same place, as a part of the whole.
pub const no_length = 1e-9;
