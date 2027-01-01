const std = @import("std");
const sizes = @import("../../constants/theater.zig");
const Orbit = @import("../Orbit.zig");
const Theater = @import("../Theater.zig");

const testing = std.testing;
const Vec = Theater.Vec;

fn between(a: Vec, b: Vec) f64 {
    var square: f64 = 0;
    for (a, b) |x, y| square += (x - y) * (x - y);
    return @sqrt(square);
}

fn along(by: Vec, axis: Vec) f64 {
    return by[0] * axis[0] + by[1] * axis[1] + by[2] * axis[2];
}

fn step(from: Vec, to: Vec) Vec {
    return .{ to[0] - from[0], to[1] - from[1], to[2] - from[2] };
}

/// The point is straight ahead of the eye, at the distance.
fn expectHeld(orbit: Orbit, theater: *const Theater) !void {
    const ahead = theater.axes().ahead;
    for (orbit.focus, theater.eye, ahead) |f, e, a| try testing.expectApproxEqAbs(f, e + a * orbit.distance, 1e-9);
}

fn visitor() Theater {
    var theater: Theater = .{};
    theater.eye = .{ 1, 6, 3 };
    theater.heading = 20;
    theater.pitch = -10;
    return theater;
}

test "orbit: the point comes to the middle of the view, at its distance" {
    var theater = visitor();
    const eye = theater.eye;
    const focus: Vec = .{ 0, 0, 2 };
    const orbit: Orbit = .attach(&theater, focus);
    try testing.expectApproxEqAbs(between(eye, focus), orbit.distance, 1e-12);
    try testing.expectEqual(20, theater.heading);
    try testing.expectEqual(null, theater.seat);
    try expectHeld(orbit, &theater);
}

test "orbit: a drag moves the eye around the point, against the drag" {
    var theater = visitor();
    var orbit: Orbit = .attach(&theater, .{ 0, 0, 2 });
    const eye = theater.eye;
    const before = theater.axes();
    orbit.turn(&theater, 0.1, 0);
    try testing.expectApproxEqAbs(20 + 0.1 * sizes.orbit.turn, theater.heading, 1e-9);
    try testing.expect(along(step(eye, theater.eye), before.right) < 0);
    try testing.expectApproxEqAbs(eye[2], theater.eye[2], 1e-9);
    try expectHeld(orbit, &theater);
    const level = theater.eye;
    orbit.turn(&theater, 0, 0.1);
    try testing.expect(theater.eye[2] > level[2]);
    try expectHeld(orbit, &theater);
    try testing.expectApproxEqAbs(orbit.distance, between(theater.eye, orbit.focus), 1e-9);
    // No farther than straight above or below.
    orbit.turn(&theater, 0, 5);
    try testing.expectEqual(-sizes.steepest, theater.pitch);
    orbit.turn(&theater, 0, -10);
    try testing.expectEqual(sizes.steepest, theater.pitch);
    try expectHeld(orbit, &theater);
}

test "orbit: the wheel changes the distance only" {
    var theater = visitor();
    var orbit: Orbit = .attach(&theater, .{ 0, 0, 2 });
    const first = orbit.distance;
    const heading = theater.heading;
    orbit.dolly(&theater, 3);
    try testing.expectApproxEqAbs(first * sizes.zoom_step * sizes.zoom_step * sizes.zoom_step, orbit.distance, 1e-9);
    try testing.expectEqual(heading, theater.heading);
    try expectHeld(orbit, &theater);
    orbit.dolly(&theater, -3);
    try testing.expectApproxEqAbs(first, orbit.distance, 1e-9);
    orbit.dolly(&theater, 1e4);
    try testing.expectEqual(sizes.orbit.nearest, orbit.distance);
    try expectHeld(orbit, &theater);
}

test "orbit: a slide moves the point across the view, with the drag" {
    var theater = visitor();
    var orbit: Orbit = .attach(&theater, .{ 0, 0, 2 });
    const to = theater.axes();
    const focus = orbit.focus;
    const distance = orbit.distance;
    orbit.pan(&theater, 0.25, 0.5);
    const by = step(focus, orbit.focus);
    // What was a quarter of the height to the left is now in the middle.
    try testing.expectApproxEqAbs(-orbit.lengthAtFocus(&theater, 0.25), along(by, to.right), 1e-9);
    try testing.expectApproxEqAbs(orbit.lengthAtFocus(&theater, 0.5), along(by, to.up), 1e-9);
    try testing.expectApproxEqAbs(0, along(by, to.ahead), 1e-9);
    try testing.expectEqual(distance, orbit.distance);
    try testing.expectEqual(to, theater.axes());
    try expectHeld(orbit, &theater);
}

test "orbit: the point moves to a place, or with a visitor who walked" {
    var theater = visitor();
    var orbit: Orbit = .attach(&theater, .{ 0, 0, 2 });
    const distance = orbit.distance;
    orbit.moveTo(&theater, .{ 3, -2, 1 });
    try testing.expectEqual(Vec{ 3, -2, 1 }, orbit.focus);
    try testing.expectEqual(distance, orbit.distance);
    try expectHeld(orbit, &theater);
    theater.eye = .{ 0, 0, 5 };
    theater.heading = 0;
    theater.pitch = 0;
    orbit.refocus(&theater);
    try testing.expectApproxEqAbs(-distance, orbit.focus[1], 1e-9);
    try testing.expectApproxEqAbs(5, orbit.focus[2], 1e-9);
    try expectHeld(orbit, &theater);
}
