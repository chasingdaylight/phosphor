//! A camera tied to a focal point: the visitor of a theater view, who looks
//! at the point from some distance and moves around it. Meters and degrees,
//! as in `Theater.zig`; drags are in fractions of the picture height.
const std = @import("std");
const sizes = @import("../constants/theater.zig");
const Theater = @import("Theater.zig");

const Orbit = @This();

const Vec = Theater.Vec;

focus: Vec,
distance: f64,

/// Ties the visitor to a point. The visitor keeps the direction and the
/// distance from the point, and the eye moves so that the point is in the
/// middle of the view.
pub fn attach(theater: *Theater, focus: Vec) Orbit {
    var distance_squared: f64 = 0;
    for (focus, theater.eye) |f, e| distance_squared += (f - e) * (f - e);
    const orbit: Orbit = .{ .focus = focus, .distance = @max(@sqrt(distance_squared), sizes.orbit.nearest) };
    orbit.updateEye(theater);
    return orbit;
}

/// Takes the point ahead of a visitor who was moved otherwise.
pub fn refocus(orbit: *Orbit, theater: *const Theater) void {
    for (&orbit.focus, theater.eye, theater.axes().ahead) |*f, e, a| f.* = e + a * orbit.distance;
}

/// Moves the eye around the point, as if the scene were dragged.
pub fn turn(orbit: *const Orbit, theater: *Theater, right: f64, down: f64) void {
    theater.heading = @mod(theater.heading + right * sizes.orbit.turn + 180, 360) - 180;
    theater.pitch = std.math.clamp(theater.pitch - down * sizes.orbit.turn, -sizes.steepest, sizes.steepest);
    orbit.updateEye(theater);
}

/// Nearer to the point for positive steps of the wheel, and farther for
/// negative ones.
pub fn dolly(orbit: *Orbit, theater: *Theater, steps: f64) void {
    orbit.distance = @max(orbit.distance * std.math.pow(f64, sizes.zoom_step, steps), sizes.orbit.nearest);
    orbit.updateEye(theater);
}

/// Moves the point and the eye across the view, as if the scene were
/// dragged.
pub fn pan(orbit: *Orbit, theater: *Theater, right: f64, down: f64) void {
    const to = theater.axes();
    const view_height = orbit.lengthAtFocus(theater, 1);
    for (&orbit.focus, to.right, to.up) |*f, r, u| f.* += view_height * (down * u - right * r);
    orbit.updateEye(theater);
}

/// Puts the point elsewhere; the eye keeps its direction and distance.
pub fn moveTo(orbit: *Orbit, theater: *Theater, focus: Vec) void {
    orbit.focus = focus;
    orbit.updateEye(theater);
}

/// The length at the point that takes `fraction` of the picture height.
pub fn lengthAtFocus(orbit: *const Orbit, theater: *const Theater, fraction: f64) f64 {
    return fraction * 2 * orbit.distance * @tan(std.math.degreesToRadians(theater.view / 2));
}

fn updateEye(orbit: *const Orbit, theater: *Theater) void {
    theater.seat = null;
    for (&theater.eye, orbit.focus, theater.axes().ahead) |*e, f, a| e.* = f - a * orbit.distance;
}
