//! The theater without its seats: dome, wall and floor, by casting a
//! ray for every pixel.
const io = @import("io.zig");
const hall = @import("hall.zig");

const Vec3 = io.Vec3;
const push = hall.push;
const at = io.in(io.Vec2, "at", 0);
const color = io.out(io.Vec4, "color", 0);

/// Of the light that falls on them.
const floor_shade = 0.16;
const wall_shade = 0.16;
/// The screen lights itself.
const screen_shade = 0.10;
/// So that the room is not lost in the dark.
const room_light = 0.003;

fn axis(v: [4]f32) Vec3 {
    return .{ v[0], v[1], v[2] };
}

export fn theater_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const x = (at[0] * 2 - 1) * push.eye[3] * push.right[3];
    const y = (1 - at[1] * 2) * push.eye[3];
    const ray = io.normalize(axis(push.ahead) + io.scale(axis(push.right), x) + io.scale(axis(push.up), y));
    const eye = axis(push.eye);
    const radius = push.dome[0];
    const from: Vec3 = .{ eye[0], eye[1], eye[2] - push.dome[1] };
    // The eye is kept inside the sphere, so there is one way out.
    const b = io.dot(from, ray);
    const c = io.dot(from, from) - radius * radius;
    const far = -b + @sqrt(@max(b * b - c, 0));
    const hit = io.scale(from + io.scale(ray, far), 1 / radius);
    const spot = hall.project(hit);
    // The floor: z = slope * y.
    const slope = push.more[2];
    const falling = ray[2] - slope * ray[1];
    const down: f32 = if (falling < 0) (slope * eye[1] - eye[2]) / falling else 1e9;
    // Taken out of the branches: neighbors decide the level of detail.
    const picture = hall.seen(io.sample(spot.at));

    var light: Vec3 = undefined;
    if (down < far) {
        const here = eye + io.scale(ray, down);
        const off = @sqrt(here[0] * here[0] + here[1] * here[1]) / radius;
        light = io.scale(hall.fallsOn(.{ 0, 0, 1 }), floor_shade * (1 - 0.5 * off * off)) + @as(Vec3, @splat(room_light));
    } else if (spot.angle <= push.more[0]) {
        light = io.scale(picture, push.more[1]) + io.scale(hall.fallsOn(.{ -hit[0], -hit[1], 0 }), screen_shade) + @as(Vec3, @splat(room_light * 0.6));
    } else {
        // Below the rim, darker toward the floor; a bright edge on top.
        const below = spot.angle - push.more[0];
        const rim: f32 = if (below < 0.008) 3 else 1;
        light = io.scale(io.scale(hall.fallsOn(.{ -hit[0], -hit[1], 0 }), wall_shade) + @as(Vec3, @splat(room_light)), rim / (1 + 3 * below));
    }
    color.* = hall.shown(light);
}
