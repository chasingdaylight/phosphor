//! The path a body leaves behind.
const std = @import("std");
const vec = @import("../render/vec.zig");

const Trail = @This();

const most = 4096;
/// Shortest piece, relative to the distance.
const piece = 0.004;

/// The last `most` points; once full, `next` is the oldest.
points: *[most]vec.Vec,
count: usize = 0,
next: usize = 0,

pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!Trail {
    return .{ .points = try arena.create([most]vec.Vec) };
}

pub fn add(trail: *Trail, point: vec.Vec) void {
    if (trail.count > 0) {
        const last = trail.at(trail.count - 1);
        if (vec.length(vec.sub(point, last)) <= piece * vec.length(point)) return;
    }
    trail.points[trail.next] = point;
    trail.next = (trail.next + 1) % most;
    trail.count = @min(trail.count + 1, most);
}

/// Replaces the points by at most `most`, counted from the oldest.
pub fn refill(trail: *Trail, points: []const vec.Vec) void {
    @memcpy(trail.points[0..points.len], points);
    trail.count = points.len;
    trail.next = points.len % most;
}

/// Counted from the oldest.
pub fn at(trail: *const Trail, index: usize) vec.Vec {
    return trail.points[(trail.next + most - trail.count + index) % most];
}
