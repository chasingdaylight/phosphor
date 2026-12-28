//! The lens of the projector and its cover, by casting a ray inside the box
//! that holds them. The glass shows the picture twice: going out through it,
//! and reflected from the dome.
const shape = @import("projector");
const lights = @import("room_lights");
const io = @import("io.zig");
const hall = @import("hall.zig");

const Vec3 = io.Vec3;
const push = hall.push;
const normal_in = io.in(io.Vec4, "normal", 0);
const from_eye = io.in(io.Vec4, "from_eye", 1);
const color = io.out(io.Vec4, "color", 0);

/// Where a ray enters and leaves a ball below the middle of the top plate.
const Ball = struct {
    met: bool,
    near: f32,
    far: f32,

    fn of(eye: Vec3, ray: Vec3, radius: f32, depth: f32) Ball {
        const from = eye + Vec3{ 0, 0, depth };
        const b = io.dot(from, ray);
        const rest = b * b - io.dot(from, from) + radius * radius;
        const half = @sqrt(@max(rest, 0));
        return .{ .met = rest > 0, .near = -b - half, .far = -b + half };
    }
};

/// Whether a lid is at this direction from the hinge.
fn covered(n: Vec3) bool {
    return n[2] * @sin(push.lids.turned) <= @abs(n[1]) * @cos(push.lids.turned);
}

fn surface(normal: Vec3, shade: f32) Vec3 {
    return hall.painted(normal, .{ 0, 0, shape.plate_top }, shade);
}

/// The part of the picture that leaves the lens at `part` of its field, 1 at
/// the edge, on the side of `n`.
fn leaving(n: Vec3, part: f32, sharpness: f32) Vec3 {
    const by = 0.5 * part / @max(@sqrt(n[0] * n[0] + n[1] * n[1]), 1e-6);
    return hall.seen(io.sampleLevel(.{ 0.5 - by * n[0], 0.5 - by * n[1] }, @max(push.more[3] - sharpness, 0)));
}

/// The picture on its way out toward `eye`. Each part of the glass passes one
/// part of the picture and sends it one way, so the glass is brightest where
/// that way leads to the eye. An eye in the beam sees the opening of the lens
/// there, lit by what is on its way to it.
fn outgoing(n: Vec3, eye: Vec3) Vec3 {
    const edge = io.acos(shape.glass_depth / shape.glass_radius);
    const part = io.acos(n[2]) / edge;
    const angle = part * shape.half_field;
    const by = @sin(angle) / @max(@sqrt(n[0] * n[0] + n[1] * n[1]), 1e-6);
    const way: Vec3 = .{ by * n[0], by * n[1], @cos(angle) };
    // The lens leans with the dome. See `hall.project`.
    const to: Vec3 = .{ eye[0], eye[1] * push.dome[3] + eye[2] * push.dome[2], eye[2] * push.dome[3] - eye[1] * push.dome[2] };
    const near = io.dot(way, to);
    const glow = io.scale(leaving(n, part, shape.sharpness), shape.scattered + shape.near_beam * io.power(near, shape.near_power));
    const eye_part = io.acos(to[2]) / shape.half_field;
    const inside: f32 = if (eye_part < 1) shape.in_beam * io.power(near, shape.beam_power) else 0;
    const picture = io.scale(glow + io.scale(leaving(to, @min(eye_part, 1), shape.beam_sharpness), inside), push.more[1]);
    const opening: f32 = if (eye_part < 1) io.power(near, shape.beam_power) else 0;
    const light = picture + io.scale(hall.painted(.{ 0, 0, 1 }, .{ 0, 0, shape.plate_top }, 1) * @as(Vec3, shape.phosphor), opening);
    // Too bright to show: keep the color.
    return io.scale(light, 1 / @max(@max(light[0], light[1]), @max(light[2], 1)));
}

export fn lens_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const way: Vec3 = .{ from_eye.*[0], from_eye.*[1], from_eye.*[2] };
    const ray = io.normalize(way);
    const eye: Vec3 = .{ push.eye[0], push.eye[1], push.eye[2] - shape.plate_top };
    const cover = Ball.of(eye, ray, shape.cover_radius, shape.cover_depth);
    const glass = Ball.of(eye, ray, shape.glass_radius, shape.glass_depth);

    // The dome in the glass. Sampled outside the branches: neighbors decide
    // the level of detail.
    const spot_on = eye + io.scale(ray, glass.near);
    const n = io.normalize(spot_on + Vec3{ 0, 0, shape.glass_depth });
    const facing = @min(@max(-io.dot(ray, n), 0), 1);
    const back = ray + io.scale(n, 2 * facing);
    const start: Vec3 = .{ spot_on[0], spot_on[1], spot_on[2] + shape.plate_top - push.dome[1] };
    const b = io.dot(start, back);
    const far = -b + @sqrt(@max(b * b - io.dot(start, start) + push.dome[0] * push.dome[0], 0));
    const spot = hall.project(io.scale(start + io.scale(back, far), 1 / push.dome[0]));
    const mirrored = hall.seen(io.sample(spot.at));
    const screen = io.scale(hall.onScreen(io.scale(back, -1), .{ 0, 0, shape.plate_top }), lights.reflects.screen);

    var light: Vec3 = @splat(0);
    var there: f32 = 1;
    const cover_out = eye + io.scale(ray, cover.near);
    const cover_in = eye + io.scale(ray, cover.far);
    const down = if (ray[2] < 0) -eye[2] / ray[2] else 0;
    const low = eye + io.scale(ray, down);
    const off = @sqrt(low[0] * low[0] + low[1] * low[1]);
    const outer = io.scale(cover_out + Vec3{ 0, 0, shape.cover_depth }, 1.0 / shape.cover_radius);
    const inner = io.scale(cover_in + Vec3{ 0, 0, shape.cover_depth }, 1.0 / shape.cover_radius);
    if (io.dot(way, .{ normal_in.*[0], normal_in.*[1], normal_in.*[2] }) > 0) {
        // Only the sides of the box that face the eye.
        there = 0;
    } else if (cover.met and cover_out[2] > 0 and covered(outer)) {
        light = surface(outer, shape.shade.cover);
    } else if (glass.met and spot_on[2] > 0) {
        const share = shape.reflected + shape.grazing * io.power(1 - facing, 5);
        const seen: f32 = if (spot.angle <= push.more[0]) share * push.more[1] * hall.past(spot) else 0;
        light = outgoing(n, io.scale(ray, -1)) + io.scale(mirrored, seen) + io.scale(screen, share);
    } else if (cover.met and cover_in[2] > 0 and covered(inner)) {
        light = surface(io.scale(inner, -1), shape.shade.inside);
    } else if (down > 0 and off < shape.hole_radius) {
        light = surface(.{ 0, 0, 1 }, if (off < shape.ring_radius) shape.shade.ring else shape.shade.hole);
    } else {
        there = 0;
    }
    const shown = hall.shown(light);
    color.* = .{ shown[0] * there, shown[1] * there, shown[2] * there, there };
}
