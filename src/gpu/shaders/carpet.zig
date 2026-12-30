//! The walls and the floor of the pit: carpet, darker where surfaces meet.
const carpet = @import("carpet");
const projector = @import("projector");
const io = @import("io.zig");
const lighting = @import("lighting.zig");

const Vec2 = io.Vec2;
const push = lighting.push;
const normal_in = io.in(io.Vec4, "normal", 0);
const from_eye = io.in(io.Vec4, "from_eye", 1);
const corner = io.in(io.Vec4, "corner", 3);
const half = io.in(io.Vec4, "half_size", 4);
const color = io.out(io.Vec4, "color", 0);

export fn carpet_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const n = normal_in.*;
    const x = push.eye[0] + from_eye.*[0];
    const y = push.eye[1] + from_eye.*[1];
    const z = push.eye[2] + from_eye.*[2];
    const level = @abs(n[2]) > 0.5;
    const at: Vec2 = if (level) .{ x, y } else if (@abs(n[0]) > 0.5) .{ y, z } else .{ x, z };
    const pixel = io.fwidth(x) + io.fwidth(y) + io.fwidth(z);

    var shade = n[3];
    inline for (carpet.spot_sizes, carpet.spot_depths) |size, depth| {
        // Spots smaller than a pixel would flicker.
        const seen = @min(@max(1.5 - pixel / size, 0), 1);
        shade *= 1 + depth * seen * (2 * noise(.{ at[0] / size, at[1] / size }) - 1);
    }
    const inward = n[0] * x + n[1] * y < 0;
    // Meters to the nearest edge in x and in y.
    const side: Vec2 = .{ (1 - @abs(corner.*[0])) * half.*[0], (1 - @abs(corner.*[1])) * half.*[1] };
    if (level) {
        const out: Vec2 = .{ @max(@abs(x) - projector.half_width, 0), @max(@abs(y) - projector.half_depth, 0) };
        shade *= occlusionFactor(carpet.bottom, @min(side[0], side[1])) * occlusionFactor(carpet.cabinet, @sqrt(out[0] * out[0] + out[1] * out[1]));
    } else {
        shade *= occlusionFactor(carpet.bottom, @max(z - push.params[2] * y, 0));
        // The other corners stand out, and only there the cap does too.
        shade *= if (inward) occlusionFactor(carpet.corner, if (@abs(n[0]) > 0.5) side[1] else side[0]) else occlusionFactor(carpet.cap, (1 - corner.*[2]) * half.*[2]);
    }
    color.* = lighting.encodeColor(lighting.painted(.{ n[0], n[1], n[2] }, .{ x, y, z }, shade));
}

/// The part of the light left at a distance from where surfaces meet.
fn occlusionFactor(comptime shadow: type, distance: f32) f32 {
    return 1 - @as(f32, shadow.depth) * @exp(-distance / @as(f32, shadow.reach));
}

/// 0 to 1, smooth between random values at whole numbers.
fn noise(at: Vec2) f32 {
    const column = @floor(at[0]);
    const row = @floor(at[1]);
    const u = eased(at[0] - column);
    const v = eased(at[1] - row);
    const low = random(column, row) * (1 - u) + random(column + 1, row) * u;
    const high = random(column, row + 1) * (1 - u) + random(column + 1, row + 1) * u;
    return low * (1 - v) + high * v;
}

fn eased(t: f32) f32 {
    return t * t * (3 - 2 * t);
}

fn random(column: f32, row: f32) f32 {
    const a: u32 = @bitCast(@as(i32, @intFromFloat(column)));
    const b: u32 = @bitCast(@as(i32, @intFromFloat(row)));
    var mixed = a *% 0x9e3779b1 ^ b *% 0x85ebca77;
    mixed = (mixed ^ (mixed >> 15)) *% 0xc2b2ae3d;
    mixed ^= mixed >> 13;
    return @as(f32, @floatFromInt(mixed & 0xffff)) / 0xffff;
}
