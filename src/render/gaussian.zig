//! The Gaussian of the beam, 1 at its middle, and its integral, for `x` in
//! sigmas, in any float type. Shared by the shaders and the processor.
const std = @import("std");
const erf = @import("erf");

pub fn at(x: anytype) @TypeOf(x) {
    return @exp(-0.5 * x * x);
}

/// From minus infinity to `x`, 0 to 1.
pub fn integral(x: anytype) @TypeOf(x) {
    const z = @abs(x) * std.math.sqrt1_2;
    const t = 1 / (1 + erf.inner * z);
    const f = erf.factors;
    const tail = 0.5 * t * (f[0] + t * (f[1] + t * (f[2] + t * (f[3] + t * f[4])))) * @exp(-z * z);
    return if (x < 0) tail else 1 - tail;
}

/// The energy at `x` left by a spot that swept from 0 to `length` at constant
/// speed while its peak changed linearly from `first` to `last`. `shape` has
/// `at` and `integral`, like this file.
pub fn swept(shape: type, x: f32, length: f32, first: f32, last: f32) f32 {
    const constant_part = shape.integral(x) - shape.integral(x - length);
    if (first == last) return first * constant_part;
    const slope = (last - first) / length;
    return (first + slope * x) * constant_part + slope * area_inverse * (shape.at(x) - shape.at(x - length));
}

/// 1 / sqrt(2 pi): makes the integral of the Gaussian 1.
const area_inverse = 0.5 * std.math.sqrt1_2 * std.math.two_sqrtpi;
