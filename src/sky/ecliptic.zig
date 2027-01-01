//! The ecliptic and the equator.
const physical = @import("../constants/physical.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");

/// The same as `toEquator`.
pub const to_equator = mat.rotX(physical.obliquity);

/// Both of J2000.
pub fn toEquator(v: vec.Vec) vec.Vec {
    return toEquatorAt(v, physical.obliquity);
}

/// Both of a date when the axis has that tilt.
pub fn toEquatorAt(v: vec.Vec, angle: f64) vec.Vec {
    return .{ v[0], v[1] * @cos(angle) - v[2] * @sin(angle), v[1] * @sin(angle) + v[2] * @cos(angle) };
}
