//! A spot of the beam: the GPU's `dotPart` and `linePart` (beam.zig),
//! added to what is there by blending.
const std = @import("std");
const display = @import("display");
const erf = @import("erf");
const io = @import("io.zig");
const shared = @import("../shared.zig");

const reach = display.reach;

const push = io.constants(shared.MarkPush);
const ends = io.in(io.Vec4, "ends", 0);
const beam = io.in(io.Vec2, "beam", 1);
/// Position along and across the sweep, its length, all in sigmas,
/// and the peak energy.
const place_out = io.out(io.Vec4, "place", 0);
const place = io.in(io.Vec4, "place", 0);
const energy = io.out(io.Vec4, "energy", 0);

export fn mark_vertex() callconv(.spirv_vertex) void {
    const corner = std.spirv.vertex_index;
    const dx = ends[2] - ends[0];
    const dy = ends[3] - ends[1];
    const length = @sqrt(dx * dx + dy * dy);
    const ux: f32 = if (length > 0) dx / length else 1;
    const uy: f32 = if (length > 0) dy / length else 0;
    const sigma = beam[0];
    const wide = reach * sigma;
    const along: f32 = if (corner & 1 == 0) -wide else length + wide;
    const across: f32 = if (corner & 2 == 0) -wide else wide;
    const x = ends[0] + along * ux - across * uy;
    const y = ends[1] + along * uy + across * ux;
    place_out.* = .{ along / sigma, across / sigma, length / sigma, beam[1] };
    std.spirv.position_out.* = .{ x / push.side * 2 - 1, y / push.side * 2 - 1, 0, 1 };
}

fn bell(x: f32) f32 {
    return @exp(-0.5 * x * x);
}

/// Integral of the bell, 0 to 1.
fn swept(x: f32) f32 {
    const z = @abs(x) * 0.70710678;
    const t = 1 / (1 + erf.inner * z);
    const f = erf.factors;
    const tail = 0.5 * t * (f[0] + t * (f[1] + t * (f[2] + t * (f[3] + t * f[4])))) * @exp(-z * z);
    return if (x < 0) tail else 1 - tail;
}

export fn mark_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const at = place.*;
    const along: f32 = if (at[2] > 0) swept(at[0]) - swept(at[0] - at[2]) else bell(at[0]);
    energy.* = .{ at[3] * bell(at[1]) * along, 0, 0, 0 };
}
