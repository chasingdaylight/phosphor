//! The camera that sees the lines of `Lines.zig`.
const vec = @import("../render/vec.zig");
const LinePush = @import("shared.zig").LinePush;

const LineCamera = @This();

eye: vec.Vec,
/// The axes of the picture and the way it looks; each of length 1 and
/// square to the others.
right: vec.Vec,
up: vec.Vec,
ahead: vec.Vec,
/// Tangent of half the vertical field.
half_field_tangent: f64,
/// Nearer than this to the eye, nothing is drawn.
near_plane: f64,

/// Sees a flat drawing one unit ahead: its second axis is -1 at the bottom
/// of the picture and 1 at the top.
pub const flat: LineCamera = .{ .eye = @splat(0), .right = .{ 1, 0, 0 }, .up = .{ 0, 1, 0 }, .ahead = .{ 0, 0, 1 }, .half_field_tangent = 1, .near_plane = 0.5 };

fn four(v: vec.Vec, last: f64) [4]f32 {
    return .{ @floatCast(v[0]), @floatCast(v[1]), @floatCast(v[2]), @floatCast(last) };
}

/// What the shaders need for a picture of this many pixels.
pub fn push(camera: *const LineCamera, width: u32, height: u32) LinePush {
    return .{
        .eye = four(camera.eye, camera.half_field_tangent),
        .right = four(camera.right, 0),
        .up = four(camera.up, 0),
        .ahead = four(camera.ahead, 0),
        .size = four(.{ @floatFromInt(width), @floatFromInt(height), camera.near_plane }, 0),
    };
}
