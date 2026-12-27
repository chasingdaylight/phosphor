//! How the picture on the dome lights the theater, for the shaders.

/// Of the light that falls on them.
pub const floor_shade = 0.16;
pub const wall_shade = 0.16;
/// The screen lights itself.
pub const screen_shade = 0.10;
/// So that the room is not lost in the dark, and the part of it on the screen.
pub const room_light = 0.003;
pub const screen_room = 0.6;
/// How much darker the floor is at the wall, and how fast the wall is toward
/// the floor.
pub const floor_fall = 0.5;
pub const wall_fall = 3;
/// The bright edge on top of the wall: radians, and times the wall's light.
pub const rim_width = 0.008;
pub const rim_light = 3;

/// The seats and the projector: times the light that falls on them, and
/// what they have without it, everywhere and more on top.
pub const box_light = 2.2;
pub const box_room = 0.02;
pub const box_top = 0.02;

/// Of the dome's light on a surface: all of it, and the parts that do not and
/// do depend on whether it faces up.
pub const falling = 0.5;
pub const sideways = 0.6;
pub const upward = 0.4;
/// How far up from where it faces the part of the dome is that lights it most.
pub const lifted = 0.6;
