//! When two stars count as the same, for `../sky/Stars.zig` and
//! `../sky/catalogs/`. Angles are in radians.
const std = @import("std");
const physical = @import("physical.zig");

/// For finding stars among the points of the object library models.
pub const library = struct {
    /// Light years. Models near the origin have no stars.
    pub const nearest = 1.0;
    /// How far a library star may be from its true direction.
    pub const max_separation = 30 * physical.arc_second;
    /// One in so many points of a model must be a star, or none counts as one: a
    /// few other points are near a star by chance.
    pub const max_points_per_star = 10;
    /// Seconds of right ascension: rounding may have put a star just before the
    /// minute, and a tenth of the seconds is no more than `max_seconds`.
    pub const rounding = 0.02;
    pub const max_seconds = 6.05;
};

/// For finding the stars among the entries of a downloaded catalog.
pub const catalog = struct {
    /// How far an entry with the number of a star may be from it: a few numbers
    /// are wrong.
    pub const max_separation_numbered = 0.1 * std.math.pi / 180.0;
    /// The same without a number, and the largest difference in magnitudes.
    pub const max_separation = 60 * physical.arc_second;
    pub const max_magnitude_difference = 1.5;
    /// This distance counts as much as one magnitude.
    pub const per_magnitude = 10 * physical.arc_second;
    /// How many times its error a parallax must be at least.
    pub const min_parallax_ratio = 5;
};
