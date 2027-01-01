const std = @import("std");
const testing = std.testing;
const Trail = @import("../Trail.zig");

/// Points after a body went around the observer for `seconds` at `rate`
/// radians a second, seen 100 times a second.
fn pointsAfter(rate: f64, seconds: f64) !usize {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var trail: Trail = try .init(arena.allocator());
    const sights: usize = @intFromFloat(seconds * 100);
    for (0..sights + 1) |i| {
        const now = @as(f64, @floatFromInt(i)) / 100;
        trail.add(.{ 100 * @cos(rate * now), 100 * @sin(rate * now), 0 }, now);
    }
    return trail.count;
}

test "trail: a point by the way gone, or by the time if the body is slow" {
    // 2.5 radians a second: a piece of 0.02 in each sight. The first sight
    // gives a point too.
    try testing.expectEqual(201, try pointsAfter(2.5, 2));
    // 0.3 radians a second: a piece in every seventh.
    try testing.expectEqual(29, try pointsAfter(0.3, 2));
    // Slow: every half second.
    try testing.expectEqual(5, try pointsAfter(0.001, 2));
    try testing.expectEqual(1, try pointsAfter(0, 2));
}
