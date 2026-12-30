const std = @import("std");
const Bezier = @import("../Bezier.zig");
const vec = @import("../../render/vec.zig");

const testing = std.testing;

test "after: even steps along the curve, however its handles are" {
    for ([_]Bezier{
        .{ .points = .{ .{ 0, 0, 0 }, .{ 0, 1, 0 }, .{ 3, 3, 1 }, .{ 4, 0, 0 } } },
        .{ .points = .{ .{ 0, 0, 0 }, .{ 0, 0, 0 }, .{ 9, 0, 0 }, .{ 10, 0, 0 } } },
    }) |curve| {
        const total = curve.length();
        const steps = 200;
        var before = curve.points[0];
        for (1..steps + 1) |i| {
            const place = curve.atDistance(total * @as(f64, @floatFromInt(i)) / steps, total);
            try testing.expectApproxEqRel(total / steps, vec.length(vec.sub(place, before)), 0.01);
            before = place;
        }
        try testing.expectEqual(curve.points[3], before);
    }
}
