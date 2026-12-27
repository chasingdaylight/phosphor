//! The error function, for `../render/beam.zig` and, on the GPU,
//! `../gpu/shaders/mark.zig`: 1 - (f1 t + f2 t^2 + ... + f5 t^5) exp(-x^2),
//! where t = 1 / (1 + inner x). The absolute error is under 1.5e-7.
//!
//! Source: Abramowitz and Stegun, "Handbook of Mathematical Functions",
//! 7.1.26.

pub const inner = 0.3275911;
pub const factors = [5]comptime_float{ 0.254829592, -0.284496736, 1.421413741, -1.453152027, 1.061405429 };
