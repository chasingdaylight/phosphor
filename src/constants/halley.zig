//! The orbit of Halley's comet, for `../sky/Sky.zig`.
const Orbit = @import("../sky/Orbit.zig");

/// At its return of 1986, from JPL Horizons (solution 75),
/// <https://ssd.jpl.nasa.gov/horizons/>; see `../data/sources.csv`. Its orbit
/// was slightly different at the other returns.
pub const orbit: Orbit = .{
    .epoch = 2446470.958961021,
    .inclination = 162.2422243,
    .node = 58.8599364,
    .perihelion = 170.7254845,
    .axis = 17.94283564,
    .year = 76.0070882,
    .eccentricity = 0.96727922717,
    .longitude = 170.7254845,
};
