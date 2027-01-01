//! How the picture on the dome lights the theater, for the shaders. The light
//! of the room itself is in `room_lights.zig`.

/// Share of the light that falls on them.
pub const floor_shade = 0.016;
pub const wall_shade = 0.016;
/// The screen lights itself.
pub const screen_shade = 0.10;
/// How much darker the floor is at the wall, and how fast the wall darkens
/// toward the floor.
pub const floor_fall = 0.5;
pub const wall_fall = 3;
/// The bright edge on top of the wall: radians, and times the wall light.
pub const rim_width = 0.008;
pub const rim_light = 3;

/// The same for the seats, the projector, and the desk, times their shade.
pub const box_light = 0.136;

/// Dome light on a surface: all of it, and the parts that do not and do
/// depend on whether it faces up.
pub const falling = 0.5;
pub const sideways = 0.6;
pub const upward = 0.4;
/// How far above its facing direction is the part of the dome that lights a
/// surface most.
pub const lifted = 0.6;
