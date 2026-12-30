//! A flat patch on the front of the computer. `out` is in steps.
pub const Color = enum { case, pale, line, recess, dark, violet, blue, red, lit };

x: [2]f32,
y: [2]f32,
out: f32 = 1,
color: Color,
