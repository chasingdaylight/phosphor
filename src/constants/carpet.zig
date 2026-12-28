//! The carpet in the pit of the projector, for the shader that draws it. A
//! photo of the theater in Dayton shows light walls with a rough cover; the
//! numbers are chosen by eye.

/// Irregular light and dark spots: how large, in meters, and by how much they
/// change the shade.
pub const Spots = struct { size: f32, depth: f32 };
pub const spots = [_]Spots{
    .{ .size = 0.006, .depth = 0.6 },
    .{ .size = 0.014, .depth = 0.35 },
    .{ .size = 0.16, .depth = 0.08 },
};

/// Where two surfaces meet, less light arrives: the part that is lost right
/// there, and the distance in meters over which that fades.
pub const Shadow = struct { depth: f32, reach: f32 };
pub const corner: Shadow = .{ .depth = 0.55, .reach = 0.22 };
pub const bottom: Shadow = .{ .depth = 0.7, .reach = 0.4 };
/// Under the edge of the cap.
pub const cap: Shadow = .{ .depth = 0.6, .reach = 0.07 };
/// On the floor, around the projector.
pub const cabinet: Shadow = .{ .depth = 0.7, .reach = 0.3 };
