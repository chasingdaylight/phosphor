//! The lens cover. The shaders also use it, so all import it by the name that
//! `build.zig` gives it.

/// From closed to open: 9 to 10 seconds
pub const travel_seconds = 9.5;
/// How far open the lids are when they leave the light: the rest of the way,
/// they are too low beside the lens to block it.
pub const clear = 0.65;
/// Radians. The lens is not a point, so the shadows of the lids have soft
/// edges.
pub const softness = 0.03;
/// The operator sees the lids as gray glass over the picture: how bright on
/// the screen, and how much they hide.
pub const lid_gray = 0.42;
pub const lid_opacity = 0.55;
