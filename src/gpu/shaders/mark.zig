//! A spot of the beam: `dotPart` and `linePart` (beam.zig) on the GPU, added
//! up by blending.
const std = @import("std");
const beam_constants = @import("beam");
const gaussian = @import("gaussian");
const io = @import("io.zig");
const shared = @import("../shared.zig");

const reach = beam_constants.reach;

const push = io.constants(shared.MarkPush);
const ends = io.in(io.Vec4, "ends", 0);
const beam = io.in(io.Vec3, "beam", 1);
/// Position along and across the sweep, and its length, all in sigmas.
const place_out = io.out(io.Vec3, "place", 0);
const place = io.in(io.Vec3, "place", 0);
/// Peak energy at the two ends.
const peaks_out = io.out(io.Vec2, "peaks", 1);
const peaks = io.in(io.Vec2, "peaks", 1);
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
    place_out.* = .{ along / sigma, across / sigma, length / sigma };
    peaks_out.* = .{ beam[1], beam[2] };
    std.spirv.position_out.* = .{ x / push.side * 2 - 1, y / push.side * 2 - 1, 0, 1 };
}

export fn mark_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const at = place.*;
    const end_peaks = peaks.*;
    const along: f32 = if (at[2] > 0) gaussian.swept(gaussian, at[0], at[2], end_peaks[0], end_peaks[1]) else end_peaks[0] * gaussian.at(at[0]);
    energy.* = .{ gaussian.at(at[1]) * along, 0, 0, 0 };
}
