//! From Gaia's magnitude G and color to the magnitude V, for
//! `../sky/catalogs/gaia.zig`.
//!
//! Source: Riello et al. 2021, A&A 649, A3, table C.2.

/// The colors between which it holds.
pub const bluest = -0.5;
pub const reddest = 5.0;
/// G - V: to be multiplied by 1, the color, its square and its cube.
pub const factors = [4]f64{ -0.02704, 0.01424, -0.2156, 0.01426 };
/// Of a star without one.
pub const usual_color = 0.7;
