//! How often a trail gets a point, for `../show/Trail.zig`. Our own values:
//! a fast body draws a smooth curve, and a slow one does not fill its trail.

/// A point is added when the body has gone this far since the last one, as
/// the observer sees it, in radians.
pub const piece = 0.02;
/// Or after this many seconds of the show, if it has moved at all.
pub const longest_wait = 0.5;
