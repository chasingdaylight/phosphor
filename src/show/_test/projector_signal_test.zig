const std = @import("std");
const sizes = @import("../../constants/lens.zig");
const dome_master = @import("../dome_master.zig");
const projector_signal = @import("../projector_signal.zig");

const testing = std.testing;

test "a lens of half a sphere changes nothing" {
    for ([_]f64{ 0, 0.25, 0.5, 0.75, 1 }) |it| try testing.expectApproxEqAbs(it, projector_signal.radius(it, 180), 1e-12);
}

test "the zenith and the springline stay, and what is between moves in" {
    try testing.expectApproxEqAbs(0, projector_signal.radius(0, sizes.field), 1e-12);
    try testing.expectApproxEqAbs(1, projector_signal.radius(1, sizes.field), 1e-12);
    // Halfway down, the lens sees the dome 38.674 degrees from its axis.
    try testing.expectApproxEqAbs(38.674 / 80.0, projector_signal.radius(0.5, sizes.field), 1e-5);
    var last: f64 = 0;
    for (1..20) |i| {
        const from_zenith = @as(f64, @floatFromInt(i)) / 20;
        const now = projector_signal.radius(from_zenith, sizes.field);
        try testing.expect(now < from_zenith and now > last);
        last = now;
    }
}

test "a spot keeps its direction" {
    var pieces = [_]dome_master.Piece{.{ .{ 0, 0 }, .{ 0.3, -0.4 } }};
    projector_signal.bend(&pieces);
    try testing.expectEqual(dome_master.Spot{ 0, 0 }, pieces[0][0]);
    const moved = pieces[0][1];
    try testing.expectApproxEqAbs(projector_signal.radius(0.5, sizes.field), @sqrt(moved[0] * moved[0] + moved[1] * moved[1]), 1e-12);
    try testing.expectApproxEqAbs(-0.75, moved[0] / moved[1], 1e-12);
}

test "spots and dots move as the ends of pieces do" {
    var pieces = [_]dome_master.Piece{.{ .{ 0, 0 }, .{ 0.3, -0.4 } }};
    var spots = pieces[0];
    var dots = [_]dome_master.Dot{.{ .at = pieces[0][1], .brightness = 0.5 }};
    projector_signal.bend(&pieces);
    projector_signal.bendSpots(&spots);
    projector_signal.bendDots(&dots);
    try testing.expectEqual(pieces[0], spots);
    try testing.expectEqual(dome_master.Dot{ .at = pieces[0][1], .brightness = 0.5 }, dots[0]);
}
