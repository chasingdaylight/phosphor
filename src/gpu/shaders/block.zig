//! The furniture of the theater: boxes, lit by the dome. The vertices also serve
//! `carpet.zig`, `lens.zig`, `mouse.zig`, `projector_mark.zig`, and `preview.zig`.
const std = @import("std");
const io = @import("io.zig");
const lighting = @import("lighting.zig");

const Vec3 = io.Vec3;
const push = lighting.push;
const center = io.in(io.Vec4, "center", 0);
const half = io.in(io.Vec4, "half", 1);
/// Its color, and how far it leans.
const tint_lean = io.in(io.Vec4, "tint_lean", 2);
const normal_out = io.out(io.Vec4, "normal", 0);
const normal_in = io.in(io.Vec4, "normal", 0);
const from_eye = io.out(io.Vec4, "from_eye", 1);
const from_eye_in = io.in(io.Vec4, "from_eye", 1);
const tint_out = io.out(io.Vec4, "tint", 2);
const tint_in = io.in(io.Vec4, "tint", 2);
/// Of the box, each from -1 to 1.
const corner_out = io.out(io.Vec4, "corner", 3);
/// Half the size of the box.
const half_out = io.out(io.Vec4, "half_size", 4);
const color = io.out(io.Vec4, "color", 0);

const near_plane = 0.05;
const far_plane = 200.0;

export fn block_vertex() callconv(.spirv_vertex) void {
    // Six vertices for each of six sides.
    const i = std.spirv.vertex_index;
    const side = i / 6;
    const k = i % 6;
    const sign: f32 = if (side & 1 == 0) -1 else 1;
    const u: f32 = if (k == 1 or k == 4 or k == 5) 1 else -1;
    const v: f32 = if (k == 2 or k == 3 or k == 5) 1 else -1;
    var corner: Vec3 = .{ u, v, sign };
    var normal: Vec3 = .{ 0, 0, sign };
    if (side < 2) {
        corner = .{ sign, u, v };
        normal = .{ sign, 0, 0 };
    } else if (side < 4) {
        corner = .{ u, sign, v };
        normal = .{ 0, sign, 0 };
    }
    const point = leaned(.{ corner[0] * half[0], corner[1] * half[1], corner[2] * half[2] });
    normal = leaned(normal);
    const c = @cos(center[3]);
    const s = @sin(center[3]);
    const x = point[0];
    const y = point[1];
    const from: Vec3 = .{
        center[0] + x * c - y * s - push.eye[0],
        center[1] + x * s + y * c - push.eye[1],
        center[2] + point[2] - push.eye[2],
    };
    normal_out.* = .{ normal[0] * c - normal[1] * s, normal[0] * s + normal[1] * c, normal[2], half[3] };
    tint_out.* = tint_lean.*;
    corner_out.* = .{ corner[0], corner[1], corner[2], 0 };
    half_out.* = half.*;
    from_eye.* = .{ from[0], from[1], from[2], 0 };
    const depth = io.dot(from, .{ push.ahead[0], push.ahead[1], push.ahead[2] });
    std.spirv.position_out.* = .{
        io.dot(from, .{ push.right[0], push.right[1], push.right[2] }) / (push.eye[3] * push.right[3]),
        -io.dot(from, .{ push.up[0], push.up[1], push.up[2] }) / push.eye[3],
        (depth - near_plane) * far_plane / (far_plane - near_plane),
        depth,
    };
}

fn leaned(v: Vec3) Vec3 {
    const c = @cos(tint_lean[3]);
    const s = @sin(tint_lean[3]);
    return .{ v[0], v[1] * c + v[2] * s, v[2] * c - v[1] * s };
}

export fn block_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const n = normal_in.*;
    const tint: Vec3 = .{ tint_in.*[0], tint_in.*[1], tint_in.*[2] };
    const here = Vec3{ push.eye[0], push.eye[1], push.eye[2] } + Vec3{ from_eye_in.*[0], from_eye_in.*[1], from_eye_in.*[2] };
    color.* = lighting.encodeColor(lighting.painted(.{ n[0], n[1], n[2] }, here, n[3]) * tint);
}
