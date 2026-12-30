//! The orbit of a planet as numbers that change with time: degrees and
//! astronomical units, on the ecliptic and equinox of J2000.
const Moving = @import("Moving.zig");

axis: Moving,
eccentricity: Moving,
inclination: Moving,
/// Mean longitude.
longitude: Moving,
/// Longitude of the perihelion.
perihelion: Moving,
/// Longitude of the ascending node.
node: Moving,
perturbation: Perturbation = .{},

/// The effect of the great planets on one another, in degrees of longitude:
/// `quadratic` times the square of the centuries, and a slow swing.
pub const Perturbation = struct { quadratic: f64 = 0, cosine: f64 = 0, sine: f64 = 0, degrees_per_century: f64 = 0 };
