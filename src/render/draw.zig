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

    fn light(placement: Placement, view: *const View, end: End) f32 {
        if (placement.depth == 0) return placement.gain * end.brightness;
        return placement.gain * @as(f32, @floatCast(depth.seen(end.brightness, placement.depth, vec.length(vec.sub(end.place, view.position)))));
    }
};

/// Of a line, or a place on it.
const End = struct {
    place: vec.Vec,
    brightness: f32,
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

/// Steps from dark to full in which a line fades, too small to be seen;
/// within one the light goes evenly.
const fade_steps = 16;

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
    var pen: ?End = null;
    for (source.records) |record| {
        const point = placement.map.apply(position(record, u));
        const end: End = .{ .place = point, .brightness = std.math.clamp(brightness(record, u), 0, 1) };
        switch (record.kind) {
            .dot => {
                const spot = view.project(point) orelse continue;
                if (view.inField(spot)) try raster.dot(beam, spot.x, spot.y, placement.light(view, end));
            },
            .move => pen = end,
            .draw => {
                if (pen) |from| try stroke(raster, view, beam, piece, .{ from, end }, placement);
                pen = end;
            },
        }
    }
}

/// The brightness goes evenly along the line from one end to the other.
fn stroke(raster: *Raster, view: *const View, beam: beam_mod.Beam, piece: f64, ends: [2]End, placement: Placement) error{OutOfMemory}!void {
    const first = ends[0].brightness;
    const change = ends[1].brightness - first;
    if (placement.gain <= 0 or @max(first, first + change) <= 0) return;
    const from = ends[0].place;
    const to = ends[1].place;
    const start = vec.sub(from, view.position);
    const end = vec.sub(to, view.position);
    const near = vec.length(start);
    const far = vec.length(end);
    if (near == 0 or far == 0) return;
    const angle = std.math.acos(std.math.clamp(vec.dot(start, end) / (near * far), -1, 1));
    // Pieces shorter than the spot would not show.
    const spot = beam.core.sigma / (@as(f64, @floatFromInt(view.size)) / 2) * view.half_field;
    const fading = @min(@ceil(@abs(change) * fade_steps), angle / spot);
    const pieces: usize = @intFromFloat(@max(1, @ceil(angle / piece), @ceil(fading)));
    const share = angle / @as(f64, @floatFromInt(pieces));
    var last = view.project(from) orelse return;
    var before = placement.light(view, ends[0]);
    for (1..pieces + 1) |i| {
        // Equal angles, not equal lengths: a line passing close by
        // turns fast there.
        const t = if (i == pieces) 1 else blk: {
            const turned = share * @as(f64, @floatFromInt(i));
            const a = near * @sin(turned);
            break :blk a / (a + far * @sin(angle - turned));
        };
        const place = vec.lerp(from, to, t);
        const next = view.project(place) orelse return;
        const level = placement.light(view, .{ .place = place, .brightness = first + change * @as(f32, @floatCast(t)) });
        if (view.inField(last) or view.inField(next)) try raster.line(beam, last.x, last.y, next.x, next.y, .{ before, level });
        before = level;
        last = next;
    }
}
