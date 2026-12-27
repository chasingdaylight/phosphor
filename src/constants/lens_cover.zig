//! The lens cover. The shaders also use it, so all import it by the name that
//! `build.zig` gives it.

/// From closed to open.
pub const travel_seconds = 5.0;
/// Radians. The lens is not a point, so the shadows of the lids have soft
/// edges.
pub const softness = 0.03;
/// The operator sees the lids as gray glass over the picture: how bright on
/// the screen, and how much they hide.
pub const lid_gray = 0.42;
pub const lid_hides = 0.55;
