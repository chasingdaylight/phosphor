//! The orbit of a moon of a planet.
const DailyAngle = @import("DailyAngle.zig");
const Name = @import("Name.zig").Name;

parent: Name,
/// North pole of the plane on which the angles are measured. Their zero is a
/// quarter turn east of it.
pole_ra: f64,
pole_dec: f64,
axis_km: f64,
eccentricity: f64,
inclination: f64,
longitude: DailyAngle,
/// Longitude of the point nearest to the planet.
periapsis: DailyAngle,
node: DailyAngle,
/// Degrees of longitude per square of the centuries: the tides speed it up.
quadratic: f64 = 0,
