//! When a star counts as the same as another, for `../sky/Stars.zig` and
//! `../sky/catalogs/`. Angles are in radians.
const std = @import("std");
const physical = @import("physical.zig");

/// The points of the object library's models, to find the stars in them.
pub const library = struct {
    /// Light years. Models near the origin have no star in them.
    pub const nearest = 1.0;
    /// How far a star of the object library may be from its true direction.
    pub const same = 30 * physical.arc_second;
    /// One in so many points of a model must be a star, or none is taken for
    /// one: among other points a few are near a star by chance.
    pub const least_share = 10;
    /// Seconds of right ascension: rounding may have put a star just before
    /// the minute, and a tenth of the seconds is no more than this.
    pub const rounding = 0.02;
    pub const most_seconds = 6.05;
};

/// The entries of a downloaded catalog, to find those of the stars.
pub const catalog = struct {
    /// How far an entry with the number of a star may be from it: a few
    /// numbers are wrong.
    pub const same_number = 0.1 * std.math.pi / 180.0;
    /// The same without a number, and how many magnitudes off.
    pub const same_place = 60 * physical.arc_second;
    pub const same_light = 1.5;
    /// So far off counts as much as a magnitude.
    pub const per_magnitude = 10 * physical.arc_second;
    /// How many times its error a parallax must be.
    pub const well_measured = 5;
};
