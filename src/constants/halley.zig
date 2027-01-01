//! The orbit of Halley's comet, for `../sky/Sky.zig`.
const Orbit = @import("../sky/Orbit.zig");

/// At its return of 1986, from JPL Horizons (solution 75),
/// <https://ssd.jpl.nasa.gov/horizons/>; see `../data/sources.csv`. Its orbit
/// was slightly different at the other returns.
pub const orbit: Orbit = .{
    .epoch_mjd_jpl = Orbit.mjdJplOf(2446470.958961021),
    .inclination = 162.2422243,
    .lan = 58.8599364,
    .lop = 170.7254845,
    .sma = 17.94283564,
    .period = 76.0070882,
    .ecc = 0.96727922717,
    .mean_lon = 170.7254845,
};
