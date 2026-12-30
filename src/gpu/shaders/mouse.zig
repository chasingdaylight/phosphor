//! The mouse on the desk of the operator, by casting a ray inside the box that
//! holds it. Its shape is in `../../constants/mouse.zig`.
const mouse = @import("mouse");
const io = @import("io.zig");
const lighting = @import("lighting.zig");

const Vec3 = io.Vec3;
const push = lighting.push;
const normal_in = io.in(io.Vec4, "normal", 0);
const from_eye = io.in(io.Vec4, "from_eye", 1);
const tint_in = io.in(io.Vec4, "tint", 2);
const corner = io.in(io.Vec4, "corner", 3);
const half = io.in(io.Vec4, "half_size", 4);
const color = io.out(io.Vec4, "color", 0);

const width = mouse.half_width;
const length = mouse.half_length;

/// Its height at `y`, toward the palm.
fn heightAt(y: f32) f32 {
    return mouse.height * (1 + mouse.slant * y / length);
}

/// Below 0 inside. Along a ray, it falls and then rises.
fn outside(p: Vec3) f32 {
    return io.power(@abs(p[0]) / width, mouse.squareness[0]) +
        io.power(@abs(p[1]) / length, mouse.squareness[1]) +
        io.power(@abs(p[2]) / heightAt(p[1]), mouse.squareness[2]) - 1;
}

fn normalAt(p: Vec3) Vec3 {
    const x = mouse.squareness[0] * io.power(@abs(p[0]) / width, mouse.squareness[0] - 1) / width;
    const y = mouse.squareness[1] * io.power(@abs(p[1]) / length, mouse.squareness[1] - 1) / length;
    const high = heightAt(p[1]);
    const z = mouse.squareness[2] * io.power(@max(p[2], 0) / high, mouse.squareness[2] - 1) / high;
    const slope = mouse.height * mouse.slant / length;
    return io.normalize(.{ if (p[0] < 0) -x else x, (if (p[1] < 0) -y else y) - z * p[2] / high * slope, z });
}

/// Turned about the vertical, from the box to the theater if `way` is 1, and
/// back if it is -1.
fn turned(v: Vec3, way: f32) Vec3 {
    const c = @cos(mouse.turn);
    const s = way * @sin(mouse.turn);
    return .{ v[0] * c - v[1] * s, v[0] * s + v[1] * c, v[2] };
}

/// How much of a pixel is outside a gap, whose middle is `off` away.
fn beside(off: f32, gap: f32, pixel: f32) f32 {
    return @min(@max((@abs(off) - gap / 2) / pixel + 0.5, 0), 1);
}

export fn mouse_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const way: Vec3 = .{ from_eye.*[0], from_eye.*[1], from_eye.*[2] };
    const ray = turned(io.normalize(way), -1);
    const start: Vec3 = .{ corner.*[0] * half.*[0], corner.*[1] * half.*[1], (corner.*[2] + 1) * half.*[2] };

    // The deepest place on the way, and then where the ray enters before it.
    var near: f32 = 0;
    var far: f32 = 2 * (length + width);
    for (0..16) |_| {
        const third = (far - near) / 3;
        if (outside(start + io.scale(ray, near + third)) < outside(start + io.scale(ray, far - third))) {
            far -= third;
        } else {
            near += third;
        }
    }
    const deepest = near;
    const hit = outside(start + io.scale(ray, deepest)) < 0;
    near = 0;
    far = deepest;
    for (0..12) |_| {
        const middle = (near + far) / 2;
        if (outside(start + io.scale(ray, middle)) > 0) near = middle else far = middle;
    }
    const at = start + io.scale(ray, far);
    // Pixels are about as wide as at the box.
    const pixel = @max(@max(io.fwidth(start[0]), io.fwidth(start[1])), 1e-5);

    // Only the sides of the box that face the eye.
    if (!hit or at[2] < 0 or io.dot(way, .{ normal_in.*[0], normal_in.*[1], normal_in.*[2] }) > 0) {
        color.* = .{ 0, 0, 0, 0 };
        return;
    }
    const n = normalAt(at);
    var open = beside(at[2] - mouse.seam, mouse.seam_height, pixel);
    if (at[2] > mouse.seam) {
        open = @min(open, beside(at[1] - mouse.buttons_end, mouse.gap, pixel));
        if (at[1] < mouse.buttons_end) open = @min(open, beside(@abs(at[0]) - mouse.button_width / 2.0, mouse.gap, pixel));
    }
    const here = Vec3{ push.eye[0], push.eye[1], push.eye[2] } + way + turned(at - start, 1);
    const tint: Vec3 = .{ tint_in.*[0], tint_in.*[1], tint_in.*[2] };
    const light = lighting.painted(turned(n, 1), here, normal_in.*[3]) * tint;
    color.* = lighting.encodeColor(io.scale(light, mouse.gap_light + (1 - mouse.gap_light) * open));
}
