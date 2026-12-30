//! Collects the beam marks of one picture, then deposits them on all cores, a
//! band of rows each. Wide spots are smooth, so they are deposited at half, a
//! quarter ... of the size and enlarged.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const Image = @import("Image.zig");
const beam_mod = @import("beam.zig");

const Raster = @This();

pub const max_levels = 6;
/// A level is used for spots with at least this sigma in its own pixels.
const min_sigma = 2.5;
const band_rows = 32;

const Mark = @import("../gpu/shared.zig").Mark;

const Level = struct {
    /// Unused in the first level, which draws into the image of the caller.
    energy: []f32 = &.{},
    marks: std.ArrayList(Mark) = .empty,
};

gpa: std.mem.Allocator,
io: std.Io,
size: u32,
levels: [max_levels]Level = @splat(.{}),

/// Only collects marks, for the GPU to deposit; `finish` must not be called.
pub fn collector(gpa: std.mem.Allocator, io: std.Io, size: u32) Raster {
    return .{ .gpa = gpa, .io = io, .size = size };
}

pub fn init(gpa: std.mem.Allocator, io: std.Io, size: u32) error{OutOfMemory}!Raster {
    var raster: Raster = .{ .gpa = gpa, .io = io, .size = size };
    errdefer raster.deinit();
    for (raster.levels[1..], 1..) |*level, k| {
        const side: usize = raster.sideOf(k);
        level.energy = try gpa.alloc(f32, side * side);
    }
    return raster;
}

pub fn deinit(raster: *Raster) void {
    for (&raster.levels) |*level| {
        raster.gpa.free(level.energy);
        level.marks.deinit(raster.gpa);
    }
}

pub fn sideOf(raster: *const Raster, k: usize) u32 {
    const step = @as(u32, 1) << @intCast(k);
    return @max(1, (raster.size + step - 1) / step);
}

/// A dot at pixel position (x, y).
pub fn dot(raster: *Raster, beam: beam_mod.Beam, x: f32, y: f32, brightness: f32) error{OutOfMemory}!void {
    for (beam.parts()) |part| {
        if (part.share <= 0) continue;
        try raster.add(.{ .x0 = x, .y0 = y, .x1 = x, .y1 = y, .sigma = part.sigma, .peaks = @splat(beam.dotPeak(part, brightness)) });
    }
}

/// A sweep shorter than this, in sigmas, does not visibly fade.
const min_fade_length = 0.25;

/// A line between two pixel positions, with the brightness at each. The light
/// changes linearly between them.
pub fn line(raster: *Raster, beam: beam_mod.Beam, x0: f32, y0: f32, x1: f32, y1: f32, brightness: [2]f32) error{OutOfMemory}!void {
    if (x0 == x1 and y0 == y1) return;
    const length = std.math.hypot(x1 - x0, y1 - y0);
    for (beam.parts()) |part| {
        if (part.share <= 0) continue;
        var peaks: [2]f32 = .{ beam.linePeak(part, brightness[0]), beam.linePeak(part, brightness[1]) };
        if (length < min_fade_length * part.sigma) peaks = @splat((peaks[0] + peaks[1]) / 2);
        try raster.add(.{ .x0 = x0, .y0 = y0, .x1 = x1, .y1 = y1, .sigma = part.sigma, .peaks = peaks });
    }
}

fn add(raster: *Raster, mark: Mark) error{OutOfMemory}!void {
    var k: usize = 0;
    var scale: f32 = 1;
    while (k + 1 < max_levels and mark.sigma * scale * 0.5 >= min_sigma) : (k += 1) scale *= 0.5;
    try raster.levels[k].marks.append(raster.gpa, .{
        .x0 = mark.x0 * scale,
        .y0 = mark.y0 * scale,
        .x1 = mark.x1 * scale,
        .y1 = mark.y1 * scale,
        .sigma = mark.sigma * scale,
        .peaks = mark.peaks,
    });
}

/// The highest level that has marks.
pub fn topLevel(raster: *const Raster) usize {
    var top: usize = 0;
    for (raster.levels, 0..) |level, k| {
        if (level.marks.items.len > 0) top = k;
    }
    return top;
}

pub fn clearMarks(raster: *Raster) void {
    for (&raster.levels) |*level| level.marks.clearRetainingCapacity();
}

/// `round` blacks out everything outside the circle of a dome master.
pub const Shape = enum { square, round };

/// Replaces the image, which has the size of the raster, with the picture of
/// the marks, and forgets them.
pub fn finish(raster: *Raster, image: *Image, shape: Shape) void {
    std.debug.assert(image.size == raster.size);
    const top = raster.topLevel();
    var k = top + 1;
    while (k > 0) {
        k -= 1;
        const side = raster.sideOf(k);
        var target: Image = .{ .size = side, .energy = if (k == 0) image.energy else raster.levels[k].energy };
        const wider: ?Image = if (k == top) null else .{ .size = raster.sideOf(k + 1), .energy = raster.levels[k + 1].energy };
        var group: std.Io.Group = .init;
        var first: u32 = 0;
        while (first < side) : (first += band_rows) {
            group.async(raster.io, band, .{ &target, wider, raster.levels[k].marks.items, first, @min(first + band_rows, side), k == 0 and shape == .round });
        }
        // Nothing cancels this group.
        group.await(raster.io) catch {};
        raster.levels[k].marks.clearRetainingCapacity();
    }
}

fn band(target: *Image, wider: ?Image, marks: []const Mark, first: u32, last: u32, round: bool) void {
    for (first..last) |y| {
        const row = target.row(@intCast(y));
        if (wider) |source| enlarge(row, source, @intCast(y)) else @memset(row, 0);
    }
    const low: f32 = @floatFromInt(first);
    const high: f32 = @floatFromInt(last);
    for (marks) |mark| {
        const reach = beam_constants.reach * mark.sigma;
        if (@max(mark.y0, mark.y1) + reach < low or @min(mark.y0, mark.y1) - reach > high) continue;
        if (mark.x0 == mark.x1 and mark.y0 == mark.y1) {
            beam_mod.dotPart(target, .{ first, last }, mark.sigma, mark.x0, mark.y0, mark.peaks[0]);
        } else {
            beam_mod.linePart(target, .{ first, last }, mark.sigma, mark.x0, mark.y0, mark.x1, mark.y1, mark.peaks);
        }
    }
    if (round) for (first..last) |y| {
        const radius = @as(f32, @floatFromInt(target.size)) / 2;
        const up = @as(f32, @floatFromInt(y)) + 0.5 - radius;
        const row = target.row(@intCast(y));
        const margin: usize = @intFromFloat(@round(radius - @sqrt(@max(0, radius * radius - up * up))));
        @memset(row[0..margin], 0);
        @memset(row[row.len - margin ..], 0);
    };
}

/// One row of an image twice as large as `source`, bilinear.
fn enlarge(row: []f32, source: Image, y: u32) void {
    const near = y / 2;
    const far = if (y % 2 == 1) @min(near + 1, source.size - 1) else near -| 1;
    const a = source.energy[@as(usize, near) * source.size ..][0..source.size];
    const b = source.energy[@as(usize, far) * source.size ..][0..source.size];
    for (row, 0..) |*out, x| {
        const i = x / 2;
        const j = if (x % 2 == 1) @min(i + 1, source.size - 1) else i -| 1;
        out.* = 0.5625 * a[i] + 0.1875 * (a[j] + b[i]) + 0.0625 * b[j];
    }
}
