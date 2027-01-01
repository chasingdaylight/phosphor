//! The maps to dome space for the observer.
//!
//! All spaces are right-handed. Stellar: +z the north celestial pole, +x
//! right ascension 0. Dome: +z the zenith, -y the front. An attitude (ra,
//! dec, hdg) is Rz(ra) Ry(-dec) Rx(hdg), which turns the +x axis to (ra,
//! dec); for the observer, +x is the zenith and, at heading 0, +z is north,
//! so that south is at the front. The axis choices beyond that are guesses.
const std = @import("std");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const clock = @import("../sky/clock.zig");
const precession = @import("../sky/precession.zig");
const act = @import("Action.zig");
const Stage = @import("Stage.zig");
const attitude_mod = @import("attitude.zig");

const radians = std.math.degreesToRadians;

/// For obstinate objects: +x to the right when looking to the front, +y up,
/// -z to the front.
const theater_to_dome: mat.Mat = .{ .{ -1, 0, 0 }, .{ 0, 0, 1 }, .{ 0, 1, 0 } };

/// Maps the space an object is drawn in to dome space for the observer.
pub fn frameToDome(eye: *const Stage.Body, frame: act.Frame) mat.Affine {
    const sky = skyToDome(eye);
    // Turns with the sky, but gets no closer when the observer travels.
    const rotation_only: mat.Affine = .{ .m = sky.m };
    return switch (frame) {
        .obstinate => .{ .m = theater_to_dome },
        .stellar => sky,
        .galactic => rotation_only,
        // The equator and equinox of date.
        .precess => rotation_only.after(.{ .m = precession.toJ2000(clock.centuriesAt(eye.values.get(.date)[0])) }),
    };
}

/// Stellar space to dome space for the observer.
pub fn skyToDome(eye: *const Stage.Body) mat.Affine {
    const turn = mat.transpose(attitude_mod.toMatrix(eye.values.get(.attitude)));
    const position = eye.values.get(.position);
    // Observer space: zenith +x, east +y, north +z. Backing away moves the
    // observer down the zenith line.
    const to_observer: mat.Affine = .{
        .m = turn,
        .t = vec.add(vec.scale(mat.apply(turn, position), -1), .{ eye.values.get(.backaway)[0], 0, 0 }),
    };
    const to_dome: mat.Mat = .{ .{ 0, 1, 0 }, .{ 0, 0, 1 }, .{ 1, 0, 0 } };
    const zenith = eye.values.get(.zenith);
    // Pitch leans the zenith of the scene toward the front of the dome.
    const tilt = mat.mul(mat.rotZ(radians(zenith[0])), mat.mul(mat.rotX(radians(zenith[1])), mat.rotY(radians(zenith[2]))));
    return (mat.Affine{ .m = mat.mul(tilt, to_dome) }).after(to_observer);
}
