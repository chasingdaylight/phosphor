//! The path of a `tour`, for `../show/Tour.zig`. Our own guesses.

/// For the Bezier shape (which Phosphor does not use currently): length of a
/// handle, as a part of the piece it shapes.
pub const handle = 0.4;
/// The most, as a part of the piece on the other side of the place: a long
/// piece beside a short one would bulge.
pub const max_handle = 0.5;
/// Limit of a speed relative to the mean speeds around it, so that nothing
/// moves backward.
pub const max_speed = 3;
/// Length between two stops at the same place, as a part of the whole.
pub const no_length = 1e-9;
