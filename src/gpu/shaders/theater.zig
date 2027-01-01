//! The theater without its seats: dome, wall, and floor, by casting a ray for
//! every pixel.
const theater_light = @import("theater_light");
const reflectance = @import("room_lights").reflectance;
const io = @import("io.zig");
const lighting = @import("lighting.zig");

const Vec3 = io.Vec3;
const push = lighting.push;
const at = io.in(io.Vec2, "at", 0);
const color = io.out(io.Vec4, "color", 0);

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
    // The eye is kept inside the sphere, so the ray leaves it only once.
    const b = io.dot(from, ray);
    const c = io.dot(from, from) - radius * radius;
    const far = -b + @sqrt(@max(b * b - c, 0));
    const hit = io.scale(from + io.scale(ray, far), 1 / radius);
    const spot = lighting.project(hit);
    // The floor: z = slope * y.
    const slope = push.params[2];
    const falling = ray[2] - slope * ray[1];
    const down: f32 = if (falling < 0) (slope * eye[1] - eye[2]) / falling else 1e9;
    // Sampled outside the branches: neighbors decide the level of detail.
    const picture = lighting.seen(io.sample(spot.at));

    const inward: Vec3 = .{ -hit[0], -hit[1], 0 };
    const beyond = eye + io.scale(ray, far);
    var light: Vec3 = undefined;
    if (down < far) {
        const here = eye + io.scale(ray, down);
        const off = @sqrt(here[0] * here[0] + here[1] * here[1]) / radius;
        const up: Vec3 = .{ 0, 0, 1 };
        light = io.scale(lighting.fallsOn(up), theater_light.floor_shade * (1 - theater_light.floor_fall * off * off)) + io.scale(lighting.lamps(up, here), reflectance.floor);
    } else if (spot.angle <= push.params[0]) {
        light = io.scale(picture, push.params[1] * lighting.transmittance(spot)) + io.scale(lighting.fallsOn(inward), theater_light.screen_shade) + io.scale(lighting.onScreen(-hit, beyond), reflectance.screen);
    } else {
        // Below the rim: darker toward the floor, with a bright edge on top.
        const below = spot.angle - push.params[0];
        const rim: f32 = if (below < theater_light.rim_width) theater_light.rim_light else 1;
        light = io.scale(io.scale(lighting.fallsOn(inward), theater_light.wall_shade) + io.scale(lighting.onWall(-hit, beyond), reflectance.wall), rim / (1 + theater_light.wall_fall * below));
    }
    color.* = lighting.encodeColor(light);
}
