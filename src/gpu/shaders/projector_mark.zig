//! The door of the projector with the maker's mark, from
//! `../../constants/projector_mark.zig`.
const projector_mark = @import("projector_mark");
const projector = @import("projector");
const io = @import("io.zig");
const lighting = @import("lighting.zig");
const letters = @import("letters.zig");

const Vec2 = io.Vec2;
const Vec3 = io.Vec3;
const push = lighting.push;
const normal_in = io.in(io.Vec4, "normal", 0);
const from_eye = io.in(io.Vec4, "from_eye", 1);
const color = io.out(io.Vec4, "color", 0);

const edgeCoverage = letters.edgeCoverage;

fn mix(a: Vec3, b: Vec3, part: f32) Vec3 {
    return io.scale(a, 1 - part) + io.scale(b, part);
}

export fn projector_mark_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const n = normal_in.*;
    // From the upper left corner of the square, as seen from outside, in sides
    // of the square.
    const y = push.eye[1] + from_eye.*[1];
    const at: Vec2 = .{
        (projector.half_depth + projector_mark.toward * y - projector_mark.left) / projector_mark.square,
        (projector_mark.top - push.eye[2] - from_eye.*[2]) / projector_mark.square,
    };
    const pixel = @max(@max(io.fwidth(at[0]), io.fwidth(at[1])), 1e-4);
    // Sampled outside the branch: neighbors decide the level of detail.
    const lettered = letters.cover(at);

    var shade: Vec3 = @splat(n[3]);
    if (n[0] * projector_mark.toward > 0.5 and at[0] > -1 and at[0] < 7 and at[1] > -1 and at[1] < 2) {
        const white: Vec3 = @splat(projector_mark.white);
        const inside = @min(@min(at[0], 1 - at[0]), @min(at[1], 1 - at[1]));
        shade = mix(shade, projector_mark.red, edgeCoverage(inside, pixel));
        shade = mix(shade, white, lettered);
    }
    color.* = lighting.encodeColor(lighting.painted(.{ n[0], n[1], n[2] }, .{ push.eye[0] + from_eye.*[0], y, push.eye[2] + from_eye.*[2] }, 1) * shade);
}
