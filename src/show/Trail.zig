//! The path a body leaves behind. A point is added when the body has gone
//! far enough or long enough, see `../constants/trails.zig`.
const std = @import("std");
const trails = @import("../constants/trails.zig");
const vec = @import("../render/vec.zig");

const Trail = @This();

const max_points = 4096;

/// The last `max_points` points; once full, `next` is the oldest.
points: *[max_points]vec.Vec,
count: usize = 0,
next: usize = 0,
/// Show time of the newest point.
newest: f64 = 0,

pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!Trail {
    return .{ .points = try arena.create([max_points]vec.Vec) };
}

/// Adds where the body is at show time `now`, relative to the observer, if a
/// point is due. A body that does not move gets none.
pub fn add(trail: *Trail, point: vec.Vec, now: f64) void {
    if (trail.count > 0) {
        const moved = vec.length(vec.sub(point, trail.at(trail.count - 1)));
        if (moved == 0) return;
        const far = moved >= trails.piece * vec.length(point);
        if (!far and now - trail.newest < trails.longest_wait) return;
    }
    trail.points[trail.next] = point;
    trail.next = (trail.next + 1) % max_points;
    trail.count = @min(trail.count + 1, max_points);
    trail.newest = now;
}

/// Replaces the points by at most `max_points`, counted from the oldest;
/// `newest` is the show time of the last.
pub fn refill(trail: *Trail, points: []const vec.Vec, newest: f64) void {
    @memcpy(trail.points[0..points.len], points);
    trail.count = points.len;
    trail.next = points.len % max_points;
    trail.newest = newest;
}

/// Counted from the oldest.
pub fn at(trail: *const Trail, index: usize) vec.Vec {
    return trail.points[(trail.next + max_points - trail.count + index) % max_points];
}
