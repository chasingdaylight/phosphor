//! The Gaussian of the beam, 1 at its middle, and its integral, by `x` in sigmas, in any
//! float type. For the shaders and the processor alike.
const std = @import("std");
const erf = @import("erf");

pub fn at(x: anytype) @TypeOf(x) {
    return @exp(-0.5 * x * x);
}

/// From far below up to `x`, 0 to 1.
pub fn integral(x: anytype) @TypeOf(x) {
    const z = @abs(x) * std.math.sqrt1_2;
    const t = 1 / (1 + erf.inner * z);
    const f = erf.factors;
    const tail = 0.5 * t * (f[0] + t * (f[1] + t * (f[2] + t * (f[3] + t * f[4])))) * @exp(-z * z);
    return if (x < 0) tail else 1 - tail;
}

/// At `x`, what a spot has left that swept from 0 to `length` at constant speed while its
/// peak went evenly from `first` to `last`. `shape` has `at` and `integral`, as this file.
pub fn swept(shape: type, x: f32, length: f32, first: f32, last: f32) f32 {
    const still = shape.integral(x) - shape.integral(x - length);
    if (first == last) return first * still;
    const slope = (last - first) / length;
    return (first + slope * x) * still + slope * area_inverse * (shape.at(x) - shape.at(x - length));
}

/// 1 / sqrt(2 pi): what makes the Gaussian's integral 1.
const area_inverse = 0.5 * std.math.sqrt1_2 * std.math.two_sqrtpi;
