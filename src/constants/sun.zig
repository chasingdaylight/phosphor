//! Where the Sun is on the ecliptic, for the marks of `../objects/grids.zig`.
//! Degrees, from the noon that begins J2000.
//!
//! Source: U.S. Naval Observatory, "Computing Approximate Solar
//! Coordinates", <https://aa.usno.navy.mil/faq/sun_approx>.

pub const mean_longitude = 280.459;
pub const mean_longitude_per_day = 0.98564736;
pub const anomaly = 357.529;
pub const anomaly_per_day = 0.98560028;
/// Factors of the sine of the anomaly, and of twice the anomaly.
pub const center = [2]f64{ 1.915, 0.020 };
