//! The files of star catalogs, for the readers in `../sky/catalogs/`: where
//! they have what, but for those that name their columns.
const std = @import("std");

/// A file with fewer is a part of a catalog, or something else.
pub const least_stars = 5000;
/// A mirror that sends nothing for so long is given up.
pub const patience: std.Io.Duration = .fromSeconds(60);
/// What a packed file begins with.
pub const gzip_signature = "\x1f\x8b";

/// First and last column, the first of a line being 1.
pub const Span = [2]usize;

/// The Yale Bright Star Catalogue, 5th edition.
/// <https://cdsarc.cds.unistra.fr/ftp/V/50/ReadMe>
pub const yale = struct {
    pub const hr: Span = .{ 1, 4 };
    pub const hd: Span = .{ 26, 31 };
    pub const ra = [_]Span{ .{ 76, 77 }, .{ 78, 79 }, .{ 80, 83 } };
    pub const south: Span = .{ 84, 84 };
    pub const dec = [_]Span{ .{ 85, 86 }, .{ 87, 88 }, .{ 89, 90 } };
    pub const magnitude: Span = .{ 103, 107 };
    pub const spectral: Span = .{ 128, 147 };
    pub const east: Span = .{ 149, 154 };
    pub const north: Span = .{ 155, 160 };
    pub const parallax: Span = .{ 162, 166 };
    pub const away: Span = .{ 167, 170 };

    /// The usual error of its parallaxes, in thousandths of an arc second. It
    /// states none; this is a guess for measurements from the ground.
    pub const usual_error = 5;
};

/// The Hipparcos Catalogue, `hip_main.dat`: numbers of the fields, H0 being
/// the first.
/// <https://cdsarc.cds.unistra.fr/ftp/I/239/ReadMe>
pub const hipparcos = struct {
    pub const magnitude = 5;
    pub const ra = 8;
    pub const dec = 9;
    pub const parallax = 11;
    pub const east = 12;
    pub const north = 13;
    pub const parallax_error = 16;
    pub const hd = 71;
    pub const spectral = 76;
    pub const count = 78;
};

/// The HYG database.
pub const hyg = struct {
    /// Parsecs. It stands for an unknown distance.
    pub const unknown = 100000;
};
