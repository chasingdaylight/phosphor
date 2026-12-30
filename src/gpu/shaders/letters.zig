//! Reads the lettering of the projector from its picture.
const size = @import("projector_mark").picture;
const io = @import("io.zig");

/// How much of a pixel is inside an edge that is `inside` away.
pub fn edgeCoverage(inside: f32, pixel: f32) f32 {
    return @min(@max(inside / pixel + 0.5, 0), 1);
}

/// How much of a pixel the letters cover; `at` is in sides of the square of the
/// mark. Not for use inside branches.
pub fn cover(at: io.Vec2) f32 {
    const part: io.Vec2 = .{ at[0] * size.per_side / size.columns, at[1] * size.per_side / size.rows };
    const found = io.sampleLettering(part)[3];
    // Beyond the picture, its edge would repeat as a streak.
    const inside = part[0] > 0 and part[0] < 1 and part[1] > 0 and part[1] < 1;
    return if (inside) found else 0;
}
