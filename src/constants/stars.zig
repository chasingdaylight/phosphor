//! The brightness of the stars and the letters in their names.
const std = @import("std");

/// The magnitudes of the brightnesses 1 and 0.
pub const brightest = -1.46;
pub const darkest = 7.96;

/// How many times the light doubles in a magnitude.
pub const doublings = 0.4 * std.math.log2(10.0);

/// Bayer's letters, from 1.
pub const greek = [_][]const u8{
    "alpha",
    "beta",
    "gamma",
    "delta",
    "epsilon",
    "zeta",
    "eta",
    "theta",
    "iota",
    "kappa",
    "lambda",
    "mu",
    "nu",
    "xi",
    "omicron",
    "pi",
    "rho",
    "sigma",
    "tau",
    "upsilon",
    "phi",
    "chi",
    "psi",
    "omega",
};
