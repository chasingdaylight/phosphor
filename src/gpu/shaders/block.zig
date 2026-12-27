//! Seats and the projector: boxes, lit by the dome.
const std = @import("std");
const lit = @import("theater_light");
const io = @import("io.zig");
const hall = @import("hall.zig");

const Vec3 = io.Vec3;
const push = hall.push;
const center = io.in(io.Vec4, "center", 0);
const half = io.in(io.Vec4, "half", 1);
const normal_out = io.out(io.Vec4, "normal", 0);
const normal_in = io.in(io.Vec4, "normal", 0);
const color = io.out(io.Vec4, "color", 0);

const nearest = 0.05;
const farthest = 200.0;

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
    const c = @cos(center[3]);
    const s = @sin(center[3]);
    const x = corner[0] * half[0];
    const y = corner[1] * half[1];
    const from: Vec3 = .{
        center[0] + x * c - y * s - push.eye[0],
        center[1] + x * s + y * c - push.eye[1],
        center[2] + corner[2] * half[2] - push.eye[2],
    };
    normal_out.* = .{ normal[0] * c - normal[1] * s, normal[0] * s + normal[1] * c, normal[2], half[3] };
    const depth = io.dot(from, .{ push.ahead[0], push.ahead[1], push.ahead[2] });
    std.spirv.position_out.* = .{
        io.dot(from, .{ push.right[0], push.right[1], push.right[2] }) / (push.eye[3] * push.right[3]),
        -io.dot(from, .{ push.up[0], push.up[1], push.up[2] }) / push.eye[3],
        (depth - nearest) * farthest / (farthest - nearest),
        depth,
    };
}

export fn block_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const n = normal_in.*;
    const light = hall.fallsOn(.{ n[0], n[1], n[2] });
    color.* = hall.shown(io.scale(io.scale(light, lit.box_light) + @as(Vec3, @splat(lit.box_room + lit.box_top * @max(n[2], 0))), n[3]));
}
