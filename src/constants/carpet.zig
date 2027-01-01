//! The carpet in the pit of the projector, for the shader that draws it. A
//! photo of the theater in Dayton shows light walls with a rough cover; the
//! numbers are chosen by eye.

/// Irregular light and dark spots: how large each kind is, in meters, and by
/// how much it changes the shade.
pub const spot_sizes = [_]f32{ 0.006, 0.014, 0.16 };
pub const spot_depths = [_]f32{ 0.6, 0.35, 0.08 };

/// Where two surfaces meet, less light arrives: `depth` is the part that is
/// lost right there, and `reach` the distance in meters over which that fades.
pub const corner = struct {
    pub const depth = 0.55;
    pub const reach = 0.22;
};
pub const bottom = struct {
    pub const depth = 0.7;
    pub const reach = 0.4;
};
/// Under the edge of the cap.
pub const cap = struct {
    pub const depth = 0.6;
    pub const reach = 0.07;
};
/// On the floor, around the projector.
pub const cabinet = struct {
    pub const depth = 0.7;
    pub const reach = 0.3;
};
