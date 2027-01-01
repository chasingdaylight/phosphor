//! The shapes of the galaxies that `../objects/galaxies.zig` draws. The dots
//! are our own, placed at random; the winding of the arms and the size of
//! each part were fitted to the look of the Digistar galaxies.
const galaxies = @import("../objects/galaxies.zig");

const Knot = galaxies.Knot;
const Spiral = galaxies.Spiral;

pub const spiral: Spiral = .{ .seed = 51, .plane = .xz, .dots = 3100, .bulge = 0.24, .arms = 0.44, .arm_count = 5, .center = .{ -0.03, 0.09 }, .arm_start = 0.08, .radius = 0.57, .heading = -0.03, .turns = 0.44, .arm_width = 0.13, .arm_widening = 0.1, .arm_spread = 0.045, .bulge_size = 0.075, .bulge_flatness = 0.75, .bulge_density = 0.2, .thickness = 0.017 };
/// An upright bar with a round bulge around its middle.
pub const barred: Spiral = .{ .seed = 1300, .plane = .yz, .dots = 1000, .bulge = 0.5, .arms = 0.49, .arm_start = 0.96, .radius = 1.95, .bar = 1, .bar_share = 0.6, .bar_heading = 0.25, .heading = 0.25, .turns = -0.49, .arm_width = 0.06, .arm_widening = 0.03, .arm_spread = 0.025, .bulge_size = 0.17, .bulge_flatness = 1, .thickness = 0.018, .dimmest = 0.5 };
/// Our own from outside: a short bar and its two great arms.
pub const milky_way: Spiral = .{ .seed = 2000, .plane = .yz, .dots = 3500, .bulge = 0.32, .arms = 0.45, .center = .{ 0.03, 0.05 }, .arm_start = 0.6, .radius = 2, .bar = 0.35, .bar_share = 0.28, .heading = 0.46, .turns = -0.64, .arm_width = 0.15, .arm_widening = 0.1, .bulge_size = 0.31, .bulge_flatness = 1, .bulge_density = 0.2, .thickness = 0.06, .dimmest = 0.5 };

/// For the spirals: how far out the disk is `e` times thinner, as a part of
/// the radius.
pub const disk_fall = 0.3;

pub const elliptical = struct {
    pub const seed = 87;
    pub const dots = 500;
    pub const axes = [3]f64{ 0.62, 0.92, 1 };
    pub const dimmest = 0.5;
    /// The higher, the denser in the middle.
    pub const density = 2.2;
};

/// A loose cloud drawn out along y, before the origin on +y: brightest around
/// its middle, with a dense knot at its near end and a wisp off to the side.
pub const irregular = [_]Knot{
    .{ .dots = 1150, .center = .{ 0.13, 0.92, 0.1 }, .size = .{ 0.155, 0.17, 0.19 } },
    .{ .dots = 940, .center = .{ 0.12, 1.21, 0.16 }, .size = .{ 0.107, 0.132, 0.05 } },
    .{ .dots = 615, .center = .{ 0.33, 0.51, 0.06 }, .size = .{ 0.096, 0.096, 0.107 } },
    .{ .dots = 480, .center = .{ 0.33, 0.5, 0.07 }, .size = .{ 0.02, 0.063, 0.021 } },
    .{ .dots = 195, .center = .{ 0.24, 0.72, 0.03 }, .size = .{ 0.021, 0.159, 0.02 } },
    .{ .dots = 170, .center = .{ 0.41, 0.3, 0.28 }, .size = .{ 0.02, 0.024, 0.02 } },
};
pub const irregular_seed = 6822;
