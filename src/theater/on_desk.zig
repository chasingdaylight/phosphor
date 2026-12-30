//! Places the boxes of what is on the desk of the operator.
const desk = @import("../constants/console.zig").desk;
const Part = @import("Part.zig");

/// Something that lies on the desk, or `up` from it.
pub fn onDesk(side: f64, back: f64, up: f64, half: [3]f32, light: f32, tint: [3]f32) Part {
    return .{ .side = side, .back = back, .height = desk.height + up + half[2], .half = half, .shade = light, .tint = tint };
}
