//! Draws models into an image through a view.
const std = @import("std");
const Raster = @import("Raster.zig");
const Model = @import("../model/Model.zig");
const View = @import("View.zig");
const beam_mod = @import("beam.zig");
const vec = @import("vec.zig");
const mat = @import("mat.zig");
const depth = @import("depth.zig");

/// Where a model stands in the view's space, in light years, and how
/// bright.
pub const Placement = struct {
    map: mat.Affine = .{},
    gain: f32 = 1,
    depth: depth.Power = 0,
};

/// Farthest, in spot radii, that the straight pieces of a line may
/// stray from its curve in the fisheye.
const tolerance = 0.05;

/// The angle a piece may span for that, by the arc's sagitta with a
/// radius of curvature of half the image.
fn pieceAngle(view: *const View, beam: beam_mod.Beam) f64 {
    const half = @as(f64, @floatFromInt(view.size)) / 2;
    const chord = @sqrt(8 * half * tolerance * beam.core.sigma);
    return std.math.clamp(chord / half * view.half_field, std.math.degreesToRadians(0.25), std.math.degreesToRadians(10.0));
}

fn position(record: Model.Record, u: f64) vec.Vec {
    const delta = record.delta orelse return record.point.pos;
    return vec.add(record.point.pos, vec.scale(delta.pos, u));
}

fn brightness(record: Model.Record, u: f32) f32 {
    const delta = record.delta orelse return record.point.brightness;
    return record.point.brightness + u * delta.brightness;
}

/// Draws one model at parameter `u` (0 to 1; only parametric models
/// change with it).
pub fn model(raster: *Raster, view: *const View, beam: beam_mod.Beam, source: *const Model, u: f32, placement: Placement) error{OutOfMemory}!void {
    const piece = pieceAngle(view, beam);
    var pen: ?vec.Vec = null;
    for (source.records) |record| {
        const point = placement.map.apply(position(record, u));
        const light: Light = .{ .gain = placement.gain, .brightness = std.math.clamp(brightness(record, u), 0, 1), .depth = placement.depth };
        switch (record.kind) {
            .dot => {
                const spot = view.project(point) orelse continue;
                if (view.inField(spot)) try raster.dot(beam, spot.x, spot.y, light.at(view, point));
            },
            .move => pen = point,
            .draw => {
                if (pen) |from| try stroke(raster, view, beam, piece, from, point, light);
                pen = point;
            },
        }
    }
}

const Light = struct {
    gain: f32,
    brightness: f32,
    depth: depth.Power,

    fn at(light: Light, view: *const View, point: vec.Vec) f32 {
        if (light.depth == 0) return light.gain * light.brightness;
        return light.gain * @as(f32, @floatCast(depth.seen(light.brightness, light.depth, vec.length(vec.sub(point, view.position)))));
    }
};

fn stroke(raster: *Raster, view: *const View, beam: beam_mod.Beam, piece: f64, from: vec.Vec, to: vec.Vec, light: Light) error{OutOfMemory}!void {
    if (light.gain <= 0 or light.brightness <= 0) return;
    const start = vec.sub(from, view.position);
    const end = vec.sub(to, view.position);
    const near = vec.length(start);
    const far = vec.length(end);
    if (near == 0 or far == 0) return;
    const angle = std.math.acos(std.math.clamp(vec.dot(start, end) / (near * far), -1, 1));
    const pieces: usize = @intFromFloat(@max(1, @ceil(angle / piece)));
    const share = angle / @as(f64, @floatFromInt(pieces));
    var last = view.project(from) orelse return;
    var before: f64 = 0;
    for (1..pieces + 1) |i| {
        // Equal angles, not equal lengths: a line passing close by
        // turns fast there.
        const t = if (i == pieces) 1 else blk: {
            const turned = share * @as(f64, @floatFromInt(i));
            const a = near * @sin(turned);
            break :blk a / (a + far * @sin(angle - turned));
        };
        const next = view.project(vec.lerp(from, to, t)) orelse return;
        const level = light.at(view, vec.lerp(from, to, (before + t) / 2));
        before = t;
        if (view.inField(last) or view.inField(next)) try raster.line(beam, last.x, last.y, next.x, next.y, level);
        last = next;
    }
}
