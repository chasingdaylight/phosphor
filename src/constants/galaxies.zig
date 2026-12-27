//! The shapes of the galaxies that `../objects/galaxies.zig` draws: our own,
//! from no survey or picture.
const galaxies = @import("../objects/galaxies.zig");

const Knot = galaxies.Knot;
const Spiral = galaxies.Spiral;

pub const spiral: Spiral = .{ .seed = 51, .plane = .xz, .dots = 3100, .bulge = 0.2, .arms = 0.6, .radius = 0.7, .bulge_size = 0.05, .turns = 1.1, .thickness = 0.012 };
pub const barred: Spiral = .{ .seed = 1300, .plane = .yz, .dots = 1400, .bulge = 0.15, .arms = 0.6, .radius = 2, .bar = 0.75, .bulge_size = 0.13, .turns = 0.55, .thickness = 0.05, .dimmest = 0.5 };
/// Ours from outside: a short bar and four arms.
pub const milky_way: Spiral = .{ .seed = 2000, .plane = .yz, .dots = 3500, .bulge = 0.15, .arms = 0.6, .arm_count = 4, .radius = 2, .bar = 0.5, .bulge_size = 0.13, .turns = 0.6, .thickness = 0.04, .dimmest = 0.5 };

// What the spirals have in common.

/// Of the dots of the bulge, if there is a bar.
pub const bar_share = 0.7;
/// Of the bulge's other two sizes to the first.
pub const bulge_flatness = 0.6;
/// Where the arms begin without a bar, as a part of the radius.
pub const arm_start = 0.12;
/// Across an arm in radians, at its inner end and how much more at the outer.
pub const arm_width = 0.10;
pub const arm_widening = 0.06;
/// Outward from the arm, as a part of the distance from the center.
pub const arm_spread = 0.05;
/// How far out the disk is `e` times thinner, as a part of the radius.
pub const disk_fall = 0.3;

pub const elliptical = struct {
    pub const seed = 87;
    pub const dots = 900;
    pub const axes = [3]f64{ 0.55, 1, 0.8 };
    pub const dimmest = 0.5;
    /// The higher, the denser in the middle.
    pub const density = 2.2;
};

/// A loose cloud with a bar, knots and a wisp, before the origin on +y.
pub const irregular = [_]Knot{
    .{ .dots = 1300, .center = .{ 0, 0.9, 0 }, .size = .{ 0.24, 0.16, 0.1 } },
    .{ .dots = 800, .center = .{ 0.05, 0.9, 0.02 }, .size = .{ 0.2, 0.05, 0.035 } },
    .{ .dots = 350, .center = .{ 0.25, 0.75, 0.14 }, .size = .{ 0.04, 0.05, 0.04 } },
    .{ .dots = 250, .center = .{ -0.2, 1.05, -0.12 }, .size = .{ 0.05, 0.06, 0.04 } },
    .{ .dots = 200, .center = .{ -0.02, 0.7, 0.2 }, .size = .{ 0.03, 0.04, 0.03 } },
    .{ .dots = 350, .center = .{ -0.15, 1.1, 0.2 }, .size = .{ 0.16, 0.12, 0.06 } },
    .{ .dots = 250, .center = .{ 0.3, 1, -0.2 }, .size = .{ 0.12, 0.1, 0.05 } },
};
pub const irregular_seed = 6822;
