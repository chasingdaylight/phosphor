//! Light in the theater. The picture on the dome is the only lamp.
const lit = @import("theater_light");
const io = @import("io.zig");
const shared = @import("../shared.zig");
const cover = @import("../cover.zig");

const Vec3 = io.Vec3;

pub const push = io.constants(shared.TheaterPush);

/// Texture coordinates of the dome picture toward `direction` from the dome
/// center, and the angle from its zenith.
pub const Spot = struct { at: io.Vec2, angle: f32 };

/// As `View.project`: the front at the bottom, the right of the audience
/// (-x, facing the front) at the right.
pub fn project(direction: Vec3) Spot {
    // Undo the lean of the dome about the x axis.
    const sine = push.dome[2];
    const cosine = push.dome[3];
    const y = direction[1] * cosine + direction[2] * sine;
    const z = direction[2] * cosine - direction[1] * sine;
    const angle = io.acos(z);
    const flat = @sqrt(direction[0] * direction[0] + y * y);
    const radius: f32 = if (flat > 1e-6) 0.5 * angle / push.more[0] / flat else 0;
    return .{ .at = .{ 0.5 - radius * direction[0], 0.5 - radius * y }, .angle = angle };
}

/// Share of the light that the lens cover lets through to a spot.
pub fn past(spot: Spot) f32 {
    return cover.past(push.lids, 2 * spot.at[0] - 1, 2 * spot.at[1] - 1);
}

/// The dome picture is already read as light.
pub fn seen(found: io.Vec4) Vec3 {
    return .{ found[0], found[1], found[2] };
}

pub fn shown(light: Vec3) io.Vec4 {
    return .{ io.coded(@min(light[0], 1)), io.coded(@min(light[1], 1)), io.coded(@min(light[2], 1)), 1 };
}

/// Light from the dome on a surface facing `normal`.
pub fn fallsOn(normal: Vec3) Vec3 {
    const lifted = io.normalize(.{ normal[0], normal[1], @max(normal[2], 0) + lit.lifted });
    const spot = project(lifted);
    const near = seen(io.sampleLevel(spot.at, @max(push.more[3] - 2, 0)));
    // The open share of the dome is about the sine of the lid angle.
    const open = @min(push.lids.sine, 1);
    const all = io.scale(seen(io.sampleLevel(.{ 0.5, 0.5 }, push.more[3])), open);
    return io.scale(io.scale(near, past(spot)) + all, lit.falling * push.more[1] * (lit.sideways + lit.upward * normal[2]));
}
