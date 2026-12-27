//! Draws the stage as the dome sees it.
//!
//! Spaces, all right-handed. Stellar: +z the north celestial pole,
//! +x right ascension 0. Dome: +z the zenith, -y the front. An
//! attitude (ra, dec, hdg) is Rz(ra) Ry(-dec) Rx(hdg), which turns
//! the +x axis to (ra, dec); for the observer +x is the zenith and,
//! at heading 0, +z is north, so that south is at the front. The axis choices beyond that are guesses.
const std = @import("std");
const display = @import("../constants/display.zig");
const limits = @import("../constants/limits.zig");
const Raster = @import("../render/Raster.zig");
const View = @import("../render/View.zig");
const beam_mod = @import("../render/beam.zig");
const draw = @import("../render/draw.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const clock = @import("../sky/clock.zig");
const precession = @import("../sky/precession.zig");
const act = @import("Action.zig");
const Stage = @import("Stage.zig");
const orient = @import("attitude.zig");
const Trail = @import("Trail.zig");
const Model = @import("../model/Model.zig");

pub const Painter = struct {
    view: View,
    beams: [4]beam_mod.Beam,

    pub fn init(size: u32) Painter {
        var painter: Painter = .{
            .view = View.init(.{ 0, 0, 1 }, .{ 0, -1, 0 }, 180, size) catch unreachable,
            .beams = undefined,
        };
        painter.setBeam(1, .{});
        return painter;
    }

    /// How thick the beam is, 1 being usual, and how far it goes out of
    /// focus.
    pub fn setBeam(painter: *Painter, width: f32, defocus: beam_mod.Defocus) void {
        for (&painter.beams, display.focus_levels) |*beam, focus| beam.* = .ofWidth(painter.view.size, focus, width, defocus);
    }

    pub fn paint(painter: *const Painter, raster: *Raster, stage: *const Stage) error{OutOfMemory}!void {
        const eye = &stage.bodies.items[Stage.observer];
        const everything = stage.light();
        const sky = skyToDome(eye);
        for (stage.bodies.items[1..], 1..) |body, index| {
            const frame = body.drawn orelse continue;
            try painter.one(raster, stage, @intCast(index), frameToDome(eye, frame), everything, .{}, 0);
        }
        for (stage.bodies.items[1..]) |*body| if (body.trail) |*trail| {
            const level: f32 = @floatCast(body.values.get(.brightness)[0] / 100);
            try painter.path(raster, trail, sky, eye.values.get(.position), everything * level * stage.trailLight());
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

    /// What a member takes from its parent, unless it has its own.
    const Inherited = struct {
        percent: f64 = 100,
        phase: ?f64 = null,
        focus: u8 = 3,
        sharp: bool = false,
        passes: u8 = 1,
    };

    fn one(painter: *const Painter, raster: *Raster, stage: *const Stage, index: u32, outer: mat.Affine, gain: f32, parent: Inherited, depth: usize) error{OutOfMemory}!void {
        const item = &stage.bodies.items[index];
        var own: Inherited = .{
            .percent = if (item.lit) item.values.get(.brightness)[0] else parent.percent,
            .phase = parent.phase,
            .focus = item.focus orelse parent.focus,
            .sharp = item.sharp orelse parent.sharp,
            .passes = item.passes orelse parent.passes,
        };
        const level = gain * @as(f32, @floatCast(own.percent / 100));
        if (depth > limits.nesting or stage.blinkedOff(item)) return;
        var map = outer.after(placement(item));
        if (stage.shown(item)) |it| {
            map = map.after(.{ .m = it.turn });
            if (item.rendering == .phased) own.phase = it.lit;
        }
        if (level > 0) if (item.shape) |shape| {
            if (shape.frames.len > 0) {
                const count: f64 = @floatFromInt(shape.frames.len);
                const at: usize = @intFromFloat(@mod(@floor(item.values.get(.frame)[0]), count));
                if (shape.frames[at]) |model| {
                    const focus = if (own.sharp) 3 else @min(own.focus, 3);
                    const u: f32 = @floatCast(std.math.clamp(own.phase orelse item.values.get(.parameter)[0], 0, 1));
                    const passes: f32 = @floatFromInt(@max(own.passes, 1));
                    try draw.model(raster, &painter.view, painter.beams[focus], model, u, .{ .map = map, .gain = level * passes, .depth = model.depth_cue });
                }
            }
        };
        for (item.members.items) |member| try painter.one(raster, stage, member, map, gain, own, depth + 1);
    }
};

fn radians(degrees: f64) f64 {
    return std.math.degreesToRadians(degrees);
}

/// An object's own space to its parent's.
pub fn placement(body: *const Stage.Body) mat.Affine {
    return .{
        .m = mat.scaled(orient.toMatrix(body.values.get(.attitude)), body.values.get(.scale)),
        .t = body.values.get(.position),
    };
}

/// Obstinate objects: +x to the right of one who looks to the front, +y
/// up, -z to the front.
const theater_to_dome: mat.Mat = .{ .{ -1, 0, 0 }, .{ 0, 0, 1 }, .{ 0, 1, 0 } };

/// The space an object is drawn in to dome space for the observer.
pub fn frameToDome(eye: *const Stage.Body, frame: act.Frame) mat.Affine {
    const sky = skyToDome(eye);
    // Turns with the sky, but comes no nearer when the observer travels.
    const around: mat.Affine = .{ .m = sky.m };
    return switch (frame) {
        .obstinate => .{ .m = theater_to_dome },
        .stellar => sky,
        .galactic => around,
        // The equator and equinox of the date.
        .precess => around.after(.{ .m = precession.toJ2000(clock.centuriesAt(eye.values.get(.date)[0])) }),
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
