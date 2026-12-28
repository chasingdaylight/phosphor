//! Light in the theater: the picture on the dome, the house lights, the cove
//! lights, and the strobe.
const lit = @import("theater_light");
const lights = @import("room_lights");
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

/// What is seen of a box of that shade at `here`, before its color.
pub fn painted(normal: Vec3, here: Vec3, shade: f32) Vec3 {
    const picture = io.scale(fallsOn(normal), lit.box_light * shade);
    const room = lamps(normal, here);
    if (shade <= 1) return picture + io.scale(room, shade);
    // What is brighter than white is a lamp itself.
    return picture + io.scale(room, lights.reflects.lit) + @as(Vec3, @splat(lights.glow * shade));
}

/// Light of all lamps on a surface at `here`, facing `normal`.
pub fn lamps(normal: Vec3, here: Vec3) Vec3 {
    return house(push.lamps[0] + push.lamps[1], normal[2]) + cove(normal[2]) + flash(normal, here);
}

/// The same on the wall below the dome, which is lit alike all over.
pub fn onWall(inward: Vec3, here: Vec3) Vec3 {
    return house(push.lamps[0] + push.lamps[1], 0) + cove(0) + flash(inward, here);
}

/// The same on the dome.
pub fn onScreen(inward: Vec3, here: Vec3) Vec3 {
    return house(push.lamps[0] * lights.house.dark_on_screen + push.lamps[1], 0) + io.scale(coves(), lights.cove.on_screen) + flash(inward, here);
}

fn house(level: f32, up: f32) Vec3 {
    return io.scale(lights.house.color, level * @max(lights.house.around + lights.house.above * up, 0));
}

fn cove(up: f32) Vec3 {
    return io.scale(coves(), @max(lights.cove.around + lights.cove.above * up, 0));
}

fn coves() Vec3 {
    return .{ push.up[3], push.ahead[3], push.lamps[3] };
}

fn flash(normal: Vec3, here: Vec3) Vec3 {
    const toward = io.normalize(@as(Vec3, lights.strobe.place) - here);
    return @splat(push.lamps[2] * (lights.strobe.around + lights.strobe.direct * @max(io.dot(normal, toward), 0)));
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
