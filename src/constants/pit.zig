//! The walls around the projector. Meters.
//! From a photo of the theater in Dayton: the sizes are estimates by its
//! perspective, with the cabinet of the projector as the measure. That the
//! floor inside is level with the rest is a guess.

/// Inside, from the middle.
pub const half_width = 1.38;
pub const half_depth = 1.25;
/// The top of the cap.
pub const height = 1.05;
pub const thickness = 0.2;
/// The light lining of the inside.
pub const lining = 0.02;
/// The cap is as wide as the wall and stands out on the outside.
pub const cap = struct {
    pub const width = 0.25;
    pub const height = 0.05;
};
/// Metal panels with slots, along the middle of the cap.
pub const panel = struct {
    pub const half_width = 0.085;
    pub const height = 0.006;
    /// In each wall, with a gap between them.
    pub const count = 3;
    pub const gap = 0.02;
};
/// Half the thickness of the carpet on the floor.
pub const carpet_half = 0.004;
pub const outer_half_width = half_width + cap.width;
pub const outer_half_depth = half_depth + cap.width;

pub const shade = struct {
    pub const wall = 0.12;
    pub const lining = 0.42;
    pub const cap = 0.06;
    pub const panel = 0.2;
    pub const floor = 0.1;
};
