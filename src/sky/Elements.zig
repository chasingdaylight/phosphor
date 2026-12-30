//! The orbit of a planet as numbers that change with time: degrees and
//! astronomical units, on the ecliptic and equinox of J2000.
const LinearValue = @import("LinearValue.zig");

axis: LinearValue,
eccentricity: LinearValue,
inclination: LinearValue,
/// Mean longitude.
longitude: LinearValue,
/// Longitude of the perihelion.
perihelion: LinearValue,
/// Longitude of the ascending node.
node: LinearValue,
perturbation: Perturbation = .{},

/// The effect of the great planets on one another, in degrees of longitude:
/// `quadratic` times the square of the centuries, and a slow swing.
pub const Perturbation = struct { quadratic: f64 = 0, cosine: f64 = 0, sine: f64 = 0, degrees_per_century: f64 = 0 };
