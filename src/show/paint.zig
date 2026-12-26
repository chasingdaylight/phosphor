//! Draws the stage as the dome sees it.
//!
//! Spaces, all right-handed. Stellar: +z the north celestial pole,
//! +x right ascension 0. Dome: +z the zenith, -y the front. An
//! attitude (ra, dec, hdg) is Rz(ra) Ry(-dec) Rx(hdg), which turns
//! the +x axis to (ra, dec); for the observer +x is the zenith and,
//! at heading 0, +z is north, so that south is at the front (QRG
//! p. 29). The axis choices beyond that are guesses.
const std = @import("std");
const Raster = @import("../render/Raster.zig");
const View = @import("../render/View.zig");
const beam_mod = @import("../render/beam.zig");
const draw = @import("../render/draw.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const Stage = @import("Stage.zig");
const orient = @import("attitude.zig");
const Trail = @import("Trail.zig");
const Model = @import("../model/Model.zig");

const max_depth = 12;
/// Of the body's own brightness. A guess.
const trail_level = 0.5;

/// Beam focus for `adjust ... focus` 0 to 3. Guesses.
pub const focus_levels = [4]f32{ 4, 2.5, 1.6, 1 };

pub const Painter = struct {
    view: View,
    beams: [4]beam_mod.Beam,

    pub fn init(size: u32) Painter {
        var painter: Painter = .{
            .view = View.init(.{ 0, 0, 1 }, .{ 0, -1, 0 }, 180, size) catch unreachable,
            .beams = undefined,
        };
        painter.setWidth(1);
        return painter;
    }

    /// How thick the beam is; 1 is usual.
    pub fn setWidth(painter: *Painter, width: f32) void {
        for (&painter.beams, focus_levels) |*beam, focus| beam.* = .ofWidth(painter.view.size, focus, width);
    }

    pub fn paint(painter: *const Painter, raster: *Raster, stage: *const Stage) error{OutOfMemory}!void {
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
            try painter.one(raster, stage, @intCast(index), base, everything, 100, null, 0);
        }
        for (stage.bodies.items[1..]) |*body| if (body.trail) |*trail| {
            const level: f32 = @floatCast(body.values.get(.brightness)[0] / 100);
            try painter.path(raster, trail, sky, eye.values.get(.position), everything * level * trail_level);
        };
    }

    fn path(painter: *const Painter, raster: *Raster, trail: *const Trail, sky: mat.Affine, eye: vec.Vec, level: f32) error{OutOfMemory}!void {
        if (level <= 0 or trail.count < 2) return;
        var records: [2]Model.Record = undefined;
        const line: Model = .{ .arena = undefined, .records = &records };
        for (1..trail.count) |i| {
            for (&records, [_]Model.Kind{ .move, .draw }, i - 1..) |*record, kind, at| {
                record.* = .{ .kind = kind, .point = .{ .pos = vec.add(trail.at(at), eye), .brightness = 1 } };
            }
            try draw.model(raster, &painter.view, painter.beams[3], &line, 0, .{ .map = sky, .gain = level });
        }
    }

    fn one(painter: *const Painter, raster: *Raster, stage: *const Stage, index: u32, outer: mat.Affine, gain: f32, inherited: f64, phase: ?f64, depth: usize) error{OutOfMemory}!void {
        const item = &stage.bodies.items[index];
        const percent = if (item.lit) item.values.get(.brightness)[0] else inherited;
        const level = gain * @as(f32, @floatCast(percent / 100));
        if (depth > max_depth or stage.blinkedOff(item)) return;
        var lit = phase;
        var map = outer.after(placement(item));
        if (stage.shown(item)) |it| {
            map = map.after(.{ .m = it.turn });
            if (item.rendering == .phased) lit = it.lit;
        }
        if (level > 0) if (item.shape) |shape| {
            if (shape.frames.len > 0) {
                const count: f64 = @floatFromInt(shape.frames.len);
                const at: usize = @intFromFloat(@mod(@floor(item.values.get(.frame)[0]), count));
                if (shape.frames[at]) |model| {
                    const focus = if (item.sharp) 3 else @min(item.focus, 3);
                    const u: f32 = @floatCast(std.math.clamp(lit orelse item.values.get(.parameter)[0], 0, 1));
                    const passes: f32 = @floatFromInt(@max(item.passes, 1));
                    try draw.model(raster, &painter.view, painter.beams[focus], model, u, .{ .map = map, .gain = level * passes });
                }
            }
        };
        for (item.members.items) |member| try painter.one(raster, stage, member, map, gain, percent, lit, depth + 1);
    }
};

fn radians(degrees: f64) f64 {
    return std.math.degreesToRadians(degrees);
}

/// An object's own space to its parent's.
fn placement(body: *const Stage.Body) mat.Affine {
    return .{
        .m = mat.scaled(orient.toMatrix(body.values.get(.attitude)), body.values.get(.scale)),
        .t = body.values.get(.position),
    };
}

/// Stellar space to dome space for the observer.
fn skyToDome(eye: *const Stage.Body) mat.Affine {
    const turn = mat.transpose(orient.toMatrix(eye.values.get(.attitude)));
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
