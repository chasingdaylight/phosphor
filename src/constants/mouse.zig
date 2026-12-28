//! The mouse of the workstation, on its pad at the right of the keyboard. The
//! shaders also use it, by the name that `build.zig` gives it. Meters on the
//! desk of the operator, as in `workstation.zig`; the shape is our own.

pub const side = -0.345;
pub const back = 0.575;
/// Radians counterclockwise, seen from above.
pub const turn = -0.12;
/// Half the size of its pad.
pub const pad = [3]f32{ 0.1, 0.085, 0.002 };

/// The body: half of its width and length, and its height in the middle.
pub const half_width = 0.031;
pub const half_length = 0.055;
pub const height = 0.031;
/// How square it is across, along, and upward: 2 is an ellipse.
pub const squareness = [3]f32{ 2.6, 2.7, 2.2 };
/// It is this much higher at the palm, and lower at the cord.
pub const slant = 0.22;
/// The box around it is this much higher than its middle.
pub const box_height = 1.06 * height;

/// The three buttons go from the cord to here, from the middle.
pub const buttons_end = -0.012;
pub const button_width = 0.0185;
/// The gaps around them, and the seam above the bottom.
pub const gap = 0.0011;
pub const seam = 0.0075;
pub const seam_height = 0.0007;
/// The share of the light in them.
pub const gap_light = 0.15;

/// The cord, from the mouse to the wall of the desk.
pub const cord_half = 0.002;
pub const cord = [_]struct { side: f64, back: f64, up: f64, half_length: f32, turn: f32 }{
    .{ .side = -0.336, .back = 0.498, .up = 0.006, .half_length = 0.026, .turn = -0.12 },
    .{ .side = -0.325, .back = 0.441, .up = 0, .half_length = 0.036, .turn = -0.25 },
    .{ .side = -0.302, .back = 0.379, .up = 0, .half_length = 0.032, .turn = -0.45 },
    .{ .side = -0.276, .back = 0.317, .up = 0, .half_length = 0.037, .turn = -0.35 },
    .{ .side = -0.255, .back = 0.143, .up = 0, .half_length = 0.14, .turn = -0.06 },
};
