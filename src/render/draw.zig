//! Draws models into an image through a view.
const std = @import("std");
const Image = @import("Image.zig");
const Model = @import("../model/Model.zig");
const View = @import("View.zig");
const beam_mod = @import("beam.zig");
const vec = @import("vec.zig");
const mat = @import("mat.zig");

/// Where a model stands in the view's space, and how bright.
pub const Placement = struct {
    map: mat.Affine = .{},
    gain: f32 = 1,
};

/// A line is cut so that no piece spans more than this, since a
/// straight line in space is curved in a fisheye.
const piece_angle = std.math.degreesToRadians(0.5);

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
pub fn model(image: *Image, view: *const View, beam: beam_mod.Beam, source: *const Model, u: f32, placement: Placement) void {
    var pen: ?vec.Vec = null;
    for (source.records) |record| {
        const point = placement.map.apply(position(record, u));
        const level = placement.gain * std.math.clamp(brightness(record, u), 0, 1);
        switch (record.kind) {
            .dot => {
                const spot = view.project(point) orelse continue;
                if (view.inField(spot)) beam_mod.dot(image, beam, spot.x, spot.y, level);
            },
            .move => pen = point,
            .draw => {
                if (pen) |from| stroke(image, view, beam, from, point, level);
                pen = point;
            },
        }
    }
}

fn stroke(image: *Image, view: *const View, beam: beam_mod.Beam, from: vec.Vec, to: vec.Vec, level: f32) void {
    if (level <= 0) return;
    const a = vec.normalize(vec.sub(from, view.position)) orelse return;
    const b = vec.normalize(vec.sub(to, view.position)) orelse return;
    const angle = std.math.acos(std.math.clamp(vec.dot(a, b), -1, 1));
    const pieces: usize = @intFromFloat(std.math.clamp(@ceil(angle / piece_angle), 1, 720));
    var last = view.project(from) orelse return;
    for (1..pieces + 1) |i| {
        const t = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(pieces));
        const next = view.project(vec.lerp(from, to, t)) orelse return;
        if (view.inField(last) or view.inField(next)) {
            beam_mod.line(image, beam, last.x, last.y, next.x, next.y, level);
        }
        last = next;
    }
}
