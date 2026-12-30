//! Lines in space, as wide in pixels as each says, with soft edges.
const std = @import("std");
const edge = @import("lines").edge;
const io = @import("io.zig");
const shared = @import("../shared.zig");

const Vec2 = io.Vec2;
const Vec3 = io.Vec3;
const Vec4 = io.Vec4;

const push = io.constants(shared.LinePush);
const from_half = io.in(Vec4, "from_half", 0);
const to = io.in(Vec4, "to", 1);
const tint = io.in(Vec4, "tint", 2);
/// Pixels along and across the line, its length, and half its width.
const place_out = io.out(Vec4, "line_place", 0);
const place = io.in(Vec4, "line_place", 0);
const tint_out = io.out(Vec4, "tint_between", 1);
const tint_in = io.in(Vec4, "tint_between", 1);
const color = io.out(Vec4, "color", 0);

/// To the right, up, and ahead of the eye.
fn toView(point: Vec4) Vec3 {
    const off: Vec3 = .{ point[0] - push.eye[0], point[1] - push.eye[1], point[2] - push.eye[2] };
    return .{
        io.dot(off, .{ push.right[0], push.right[1], push.right[2] }),
        io.dot(off, .{ push.up[0], push.up[1], push.up[2] }),
        io.dot(off, .{ push.ahead[0], push.ahead[1], push.ahead[2] }),
    };
}

/// The point of the line from `a` to `b` that is `near` ahead of the eye.
fn clipToNear(a: Vec3, b: Vec3, near: f32) Vec3 {
    const part = (near - a[2]) / (b[2] - a[2]);
    return .{ a[0] + (b[0] - a[0]) * part, a[1] + (b[1] - a[1]) * part, near };
}

/// Pixels from the middle of the picture, to the right and down.
fn toScreen(point: Vec3) Vec2 {
    const focal = push.size[1] / (2 * push.eye[3]);
    return .{ focal * point[0] / point[2], -focal * point[1] / point[2] };
}

export fn line_vertex() callconv(.spirv_vertex) void {
    const corner = std.spirv.vertex_index;
    const near = push.size[2];
    var a = toView(from_half.*);
    var b = toView(to.*);
    const hidden = a[2] < near and b[2] < near;
    if (a[2] < near and !hidden) a = clipToNear(a, b, near);
    if (b[2] < near and !hidden) b = clipToNear(b, a, near);
    const start = toScreen(a);
    const end = toScreen(b);
    const dx = end[0] - start[0];
    const dy = end[1] - start[1];
    const length = @sqrt(dx * dx + dy * dy);
    const ux: f32 = if (length > 0) dx / length else 1;
    const uy: f32 = if (length > 0) dy / length else 0;
    const half = from_half[3];
    const wide = half + edge;
    const along: f32 = if (corner & 1 == 0) -wide else length + wide;
    const across: f32 = if (corner & 2 == 0) -wide else wide;
    const x = start[0] + along * ux - across * uy;
    const y = start[1] + along * uy + across * ux;
    place_out.* = .{ along, across, length, half };
    tint_out.* = tint.*;
    // Behind the eye: outside of what is drawn.
    std.spirv.position_out.* = if (hidden) .{ 0, 0, 2, 1 } else .{ 2 * x / push.size[0], 2 * y / push.size[1], 0, 1 };
}

export fn line_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const at = place.*;
    const past = @max(@max(-at[0], at[0] - at[2]), 0);
    const away = @sqrt(past * past + at[1] * at[1]);
    const cover = @min(@max(at[3] + 0.5 - away, 0), 1) * tint_in.*[3];
    color.* = .{ tint_in.*[0] * cover, tint_in.*[1] * cover, tint_in.*[2] * cover, cover };
}
