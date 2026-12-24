//! The dome master's view: an ideal equidistant fisheye looking
//! along `up` (the zenith, at the image center), with `front` at the
//! bottom of the frame and the audience's right at the right.
const std = @import("std");
const vec = @import("vec.zig");

const View = @This();

position: vec.Vec = .{ 0, 0, 0 },
up: vec.Vec,
front: vec.Vec,
right: vec.Vec,
/// Half of the field of view, in radians.
half_field: f64,
size: u32,

pub const Spot = struct {
    x: f32,
    y: f32,
    /// Angle from `up`, in radians.
    angle: f64,
};

/// `front` is made perpendicular to `up`. Fails if either is zero or
/// they are parallel.
pub fn init(up: vec.Vec, front: vec.Vec, field_degrees: f64, size: u32) error{BadDirections}!View {
    const zenith = vec.normalize(up) orelse return error.BadDirections;
    const level = vec.sub(front, vec.scale(zenith, vec.dot(front, zenith)));
    const ahead = vec.normalize(level) orelse return error.BadDirections;
    return .{
        .up = zenith,
        .front = ahead,
        .right = vec.cross(ahead, zenith),
        .half_field = std.math.degreesToRadians(field_degrees) / 2,
        .size = size,
    };
}

/// Where a point lands in the image; null at the observer's position.
pub fn project(view: *const View, point: vec.Vec) ?Spot {
    const direction = vec.normalize(vec.sub(point, view.position)) orelse return null;
    const angle = std.math.acos(std.math.clamp(vec.dot(direction, view.up), -1, 1));
    const across = vec.dot(direction, view.right);
    const ahead = vec.dot(direction, view.front);
    const flat = @sqrt(across * across + ahead * ahead);
    const half: f64 = @as(f64, @floatFromInt(view.size)) / 2;
    const radius = half * angle / view.half_field;
    const unit: [2]f64 = if (flat == 0) .{ 0, 0 } else .{ across / flat, ahead / flat };
    return .{
        .x = @floatCast(half + radius * unit[0]),
        .y = @floatCast(half + radius * unit[1]),
        .angle = angle,
    };
}

pub fn inField(view: *const View, spot: Spot) bool {
    return spot.angle <= view.half_field;
}
