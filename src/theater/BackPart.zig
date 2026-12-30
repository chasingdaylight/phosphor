//! A part of the back of a seat: `along` it from the hinge, and `out` toward
//! the visitor.
const Part = @import("Part.zig");

const BackPart = @This();

along: f64,
out: f64,
half: [3]f32,
shade: f32,

/// The box of it. The back begins at `hinge` (toward the back, and up) and
/// leans by `recline`, in radians from upright.
pub fn toPart(it: BackPart, hinge: [2]f64, recline: f64, tint: [3]f32) Part {
    return .{
        .back = hinge[0] + it.along * @sin(recline) - it.out * @cos(recline),
        .height = hinge[1] + it.along * @cos(recline) + it.out * @sin(recline),
        .half = it.half,
        .lean = @floatCast(recline),
        .shade = it.shade,
        .tint = tint,
    };
}
