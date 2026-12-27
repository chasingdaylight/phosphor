//! The shapes of the galaxies that `../objects/galaxies.zig` draws: our own,
//! from no survey or picture.
const galaxies = @import("../objects/galaxies.zig");

const Knot = galaxies.Knot;
const Spiral = galaxies.Spiral;

pub const spiral: Spiral = .{ .seed = 51, .plane = .xz, .dots = 3100, .bulge = 0.3, .arms = 0.6, .arm_count = 5, .radius = 0.65, .bulge_size = 0.045, .turns = 0.3, .arm_width = 0.09, .arm_widening = 0.05, .thickness = 0.012 };
/// Its bar is upright, a round bulge around its middle.
pub const barred: Spiral = .{ .seed = 1300, .plane = .yz, .dots = 1100, .bulge = 0.48, .arms = 0.5, .radius = 2, .bar = 0.95, .bar_share = 0.6, .heading = 0.25, .bulge_size = 0.17, .bulge_flatness = 0.8, .turns = -0.5, .arm_width = 0.05, .arm_widening = 0.03, .thickness = 0.02, .dimmest = 0.5 };
/// Ours from outside: a short bar and four arms.
pub const milky_way: Spiral = .{ .seed = 2000, .plane = .yz, .dots = 3500, .bulge = 0.25, .arms = 0.5, .arm_count = 4, .radius = 2, .bar = 0.5, .bar_share = 0.4, .heading = 0.25, .bulge_size = 0.2, .bulge_flatness = 0.9, .turns = -0.6, .thickness = 0.05, .dimmest = 0.5 };

// What the spirals have in common.

/// Where the arms begin without a bar, as a part of the radius.
pub const arm_start = 0.12;
/// Outward from the arm, as a part of the distance from the center.
pub const arm_spread = 0.05;
/// How far out the disk is `e` times thinner, as a part of the radius.
pub const disk_fall = 0.3;

pub const elliptical = struct {
    pub const seed = 87;
    pub const dots = 510;
    pub const axes = [3]f64{ 0.55, 1, 0.8 };
    pub const dimmest = 0.5;
    /// The higher, the denser in the middle.
    pub const density = 2.2;
};

/// A loose cloud drawn out along y, with a bar, knots and a wisp, before the
/// origin on +y.
pub const irregular = [_]Knot{
    .{ .dots = 1300, .center = .{ 0.2, 0.85, 0.1 }, .size = .{ 0.17, 0.3, 0.13 } },
    .{ .dots = 500, .center = .{ 0.27, 0.68, 0.12 }, .size = .{ 0.05, 0.17, 0.04 } },
    .{ .dots = 500, .center = .{ 0.12, 1.12, 0.14 }, .size = .{ 0.05, 0.17, 0.04 } },
    .{ .dots = 350, .center = .{ 0.38, 0.4, 0.05 }, .size = .{ 0.04, 0.05, 0.04 } },
    .{ .dots = 250, .center = .{ 0.02, 1.35, 0.2 }, .size = .{ 0.05, 0.06, 0.04 } },
    .{ .dots = 200, .center = .{ 0.12, 0.62, -0.03 }, .size = .{ 0.03, 0.04, 0.03 } },
    .{ .dots = 250, .center = .{ 0.25, 0.95, 0.22 }, .size = .{ 0.1, 0.12, 0.06 } },
    .{ .dots = 150, .center = .{ 0.3, 0.75, -0.1 }, .size = .{ 0.08, 0.1, 0.05 } },
};
pub const irregular_seed = 6822;
