//! A value at J2000, and its change per century.
const LinearValue = @This();

at_j2000: f64,
per_century: f64 = 0,

/// `time` is in centuries from J2000.
pub fn at(moving: LinearValue, time: f64) f64 {
    return moving.at_j2000 + moving.per_century * time;
}
