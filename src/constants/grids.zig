//! The reference lines in the sky, for `../objects/grids.zig` and
//! `../objects/boundaries.zig`: their distance and the size of their marks
//! and labels, as on the Digistar.
const physical = @import("physical.zig");

/// In light years.
pub const distance = struct {
    pub const lines = 2.6786e24 / physical.light_year;
    pub const letters = 3e25 / physical.light_year;
    pub const galaxy = 1e9;
};

/// In degrees, to either side of the line.
pub const tick = struct {
    pub const day = 0.25;
    pub const small = 0.5;
    pub const large = 1;
};

/// In degrees.
pub const letter = struct {
    /// From one letter to the next in a number.
    pub const width = 2;
    /// The same in months and years.
    pub const wide = 2.5;
    pub const height = 2.72;
    /// From a line to the middle of its label.
    pub const off = 2.18;
    pub const month_off = 2.43;
};
