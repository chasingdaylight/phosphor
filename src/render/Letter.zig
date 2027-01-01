//! A letter as closed outlines; the holes are outlines too.
pub const Point = [2]f32;

least: Point,
most: Point,
outlines: []const []const Point,
