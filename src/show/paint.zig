//! Draws the stage as the dome sees it.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const Raster = @import("../render/Raster.zig");
const View = @import("../render/View.zig");
const beam_mod = @import("../render/beam.zig");
const draw = @import("../render/draw.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const DisplayList = @import("DisplayList.zig");
const Stage = @import("Stage.zig");
const dome_space = @import("dome_space.zig");
const Trail = @import("Trail.zig");
const Model = @import("../model/Model.zig");

pub const Painter = struct {
    gpa: std.mem.Allocator,
    view: View,
    beams: [4]beam_mod.Beam,
    /// Kept from frame to frame for its memory.
    list: DisplayList = .empty,

    pub fn init(gpa: std.mem.Allocator, size: u32) Painter {
        var painter: Painter = .{
            .gpa = gpa,
            .view = View.init(.{ 0, 0, 1 }, .{ 0, -1, 0 }, 180, size) catch unreachable,
            .beams = undefined,
        };
        painter.setBeam(1, .{});
        return painter;
    }

    pub fn deinit(painter: *Painter) void {
        painter.list.deinit(painter.gpa);
    }

    /// Beam thickness (1 is normal) and how far it goes out of focus.
    pub fn setBeam(painter: *Painter, width: f32, defocus: beam_mod.Defocus) void {
        for (&painter.beams, beam_constants.focus_levels) |*beam, focus| beam.* = .ofWidth(painter.view.size, focus, width, defocus);
    }

    pub fn paint(painter: *Painter, raster: *Raster, stage: *const Stage) error{OutOfMemory}!void {
        const eye = &stage.bodies.items[Stage.observer];
        const overall = stage.light();
        const sky = skyToDome(eye);
        try painter.list.fill(painter.gpa, stage, overall);
        for (painter.list.entries.items) |entry| {
            const beam = painter.beams[entry.focus];
            try draw.model(raster, &painter.view, beam, entry.model, entry.u, .{ .map = entry.map, .gain = entry.brightness * beam.repeated(entry.passes), .depth = entry.depth_cue });
        }
        for (stage.bodies.items[1..]) |*body| if (body.trail) |*trail| {
            const level: f32 = @floatCast(body.values.get(.brightness)[0] / 100);
            try painter.drawTrail(raster, trail, sky, eye.values.get(.position), overall * level * stage.trailLight());
        };
    }

    fn drawTrail(painter: *const Painter, raster: *Raster, trail: *const Trail, sky: mat.Affine, eye: vec.Vec, level: f32) error{OutOfMemory}!void {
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
};

pub const frameToDome = dome_space.frameToDome;
pub const skyToDome = dome_space.skyToDome;
