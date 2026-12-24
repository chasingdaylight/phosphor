//! A square of accumulated beam energy, one value per pixel.
const std = @import("std");

const Image = @This();

size: u32,
energy: []f32,

pub fn init(gpa: std.mem.Allocator, size: u32) error{OutOfMemory}!Image {
    const energy = try gpa.alloc(f32, @as(usize, size) * size);
    @memset(energy, 0);
    return .{ .size = size, .energy = energy };
}

pub fn deinit(image: *Image, gpa: std.mem.Allocator) void {
    gpa.free(image.energy);
}

pub fn row(image: *Image, y: u32) []f32 {
    const start = @as(usize, y) * image.size;
    return image.energy[start..][0..image.size];
}

/// The pixel range [first, last) that centers within `reach` of
/// `low`..`high` fall in, clipped to the image.
pub fn span(image: *const Image, low: f32, high: f32, reach: f32) struct { u32, u32 } {
    const limit: f32 = @floatFromInt(image.size);
    const first = std.math.clamp(@floor(low - reach), 0, limit);
    const last = std.math.clamp(@ceil(high + reach), 0, limit);
    return .{ @intFromFloat(first), @intFromFloat(last) };
}
