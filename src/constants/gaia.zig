//! From the Gaia magnitude G and color to the magnitude V, for
//! `../sky/catalogs/gaia.zig`.
//!
//! Source: Riello et al. 2021, A&A 649, A3, table C.2.

/// The range of colors in which it holds.
pub const bluest = -0.5;
pub const reddest = 5.0;
/// G - V: factors of 1, the color, its square, and its cube.
pub const factors = [4]f64{ -0.02704, 0.01424, -0.2156, 0.01426 };
/// For a star without a color.
pub const default_color = 0.7;
