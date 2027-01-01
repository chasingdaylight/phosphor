//! How the Earth's axis has turned since J2000. Time is in centuries from
//! then.
//!
//! Source: the IAU 2006 precession, N. Capitaine, P. T. Wallace, and J.
//! Chapront 2003, Astronomy and Astrophysics 412, 567, without the powers of
//! time above the third.
const physical = @import("../constants/physical.zig");
const mat = @import("../render/mat.zig");
const clock = @import("clock.zig");

const coefficients = physical.precession;

/// Tilt of the axis to the ecliptic of the date, in radians.
pub fn tilt(time: f64) f64 {
    return at(coefficients.tilt, time);
}

/// Turns from the equator and equinox of the date to those of J2000.
pub fn toJ2000(time: f64) mat.Mat {
    return mat.transpose(fromJ2000(time));
}

fn fromJ2000(time: f64) mat.Mat {
    const zeta = at(coefficients.zeta, time);
    const z = at(coefficients.z, time);
    const theta = at(coefficients.theta, time);
    return mat.mul(mat.rotZ(z), mat.mul(mat.rotY(-theta), mat.rotZ(zeta)));
}

/// The angle in radians.
fn at(angle: [4]f64, time: f64) f64 {
    const t = clock.clampCenturies(time);
    return physical.arc_second * (angle[0] + t * (angle[1] + t * (angle[2] + t * angle[3])));
}
