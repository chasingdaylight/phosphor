//! Draws the stage as the dome sees it.
//!
//! Spaces, all right-handed. Stellar: +z the north celestial pole,
//! +x right ascension 0. Dome: +z the zenith, -y the front. An
//! attitude (ra, dec, hdg) is Rz(ra) Ry(-dec) Rx(hdg), which turns
//! the +x axis to (ra, dec); for the observer +x is the zenith and,
//! at heading 0, +z is north, so that south is at the front (QRG
//! p. 29). The axis choices beyond that are guesses.
const std = @import("std");
const Image = @import("../render/Image.zig");
const View = @import("../render/View.zig");
const beam_mod = @import("../render/beam.zig");
const draw = @import("../render/draw.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const Stage = @import("Stage.zig");

const max_depth = 12;

/// Beam focus for `adjust ... focus` 0 to 3. Guesses.
pub const focus_levels = [4]f32{ 4, 2.5, 1.6, 1 };

pub const Painter = struct {
    view: View,
    beams: [4]beam_mod.Beam,

    pub fn init(size: u32) Painter {
        var beams: [4]beam_mod.Beam = undefined;
        for (&beams, focus_levels) |*beam, focus| beam.* = .init(size, focus);
        return .{
            .view = View.init(.{ 0, 0, 1 }, .{ 0, -1, 0 }, 180, size) catch unreachable,
            .beams = beams,
        };
    }

    pub fn paint(painter: *const Painter, image: *Image, stage: *const Stage) void {
        const eye = &stage.bodies.items[Stage.observer];
        const everything: f32 = @floatCast(eye.values.get(.brightness)[0] / 100);
        const sky = skyToDome(eye);
        for (stage.bodies.items[1..], 1..) |body, index| {
            const frame = body.drawn orelse continue;
            const base: mat.Affine = switch (frame) {
                .obstinate => .{},
                // Galactic and precess are drawn as stellar for now.
                .stellar, .galactic, .precess => sky,
            };
            painter.one(image, stage, @intCast(index), base, everything, 0);
        }
    }

    fn one(painter: *const Painter, image: *Image, stage: *const Stage, index: u32, outer: mat.Affine, gain: f32, depth: usize) void {
        const item = &stage.bodies.items[index];
        const level = gain * @as(f32, @floatCast(item.values.get(.brightness)[0] / 100));
        if (level <= 0 or depth > max_depth) return;
        const map = outer.after(placement(item));
        if (item.shape) |shape| {
            if (shape.frames.len > 0) {
                const count: f64 = @floatFromInt(shape.frames.len);
                const at: usize = @intFromFloat(@mod(@floor(item.values.get(.frame)[0]), count));
                if (shape.frames[at]) |model| {
                    const focus = if (item.sharp) 3 else @min(item.focus, 3);
                    const u: f32 = @floatCast(std.math.clamp(item.values.get(.parameter)[0], 0, 1));
                    const passes: f32 = @floatFromInt(@max(item.passes, 1));
                    draw.model(image, &painter.view, painter.beams[focus], model, u, .{ .map = map, .gain = level * passes });
                }
            }
        }
        for (item.members.items) |member| painter.one(image, stage, member, map, level, depth + 1);
    }
};

fn radians(degrees: f64) f64 {
    return std.math.degreesToRadians(degrees);
}

pub fn attitude(angles: [3]f64) mat.Mat {
    return mat.mul(mat.rotZ(radians(angles[0])), mat.mul(mat.rotY(-radians(angles[1])), mat.rotX(radians(angles[2]))));
}

/// An object's own space to its parent's.
fn placement(body: *const Stage.Body) mat.Affine {
    return .{
        .m = mat.scaled(attitude(body.values.get(.attitude)), body.values.get(.scale)),
        .t = body.values.get(.position),
    };
}

/// Stellar space to dome space for the observer.
fn skyToDome(eye: *const Stage.Body) mat.Affine {
    const turn = mat.transpose(attitude(eye.values.get(.attitude)));
    const position = eye.values.get(.position);
    // Observer space: zenith +x, east +y, north +z; backing away
    // moves the observer down the zenith line.
    const seen: mat.Affine = .{
        .m = turn,
        .t = vec.add(vec.scale(mat.apply(turn, position), -1), .{ eye.values.get(.backaway)[0], 0, 0 }),
    };
    const to_dome: mat.Mat = .{ .{ 0, 1, 0 }, .{ 0, 0, 1 }, .{ 1, 0, 0 } };
    const zenith = eye.values.get(.zenith);
    // Pitch leans the scene's zenith toward the front of the dome.
    const tilt = mat.mul(mat.rotZ(radians(zenith[0])), mat.mul(mat.rotX(radians(zenith[1])), mat.rotY(radians(zenith[2]))));
    return (mat.Affine{ .m = mat.mul(tilt, to_dome) }).after(seen);
}
