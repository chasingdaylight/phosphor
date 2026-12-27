const std = @import("std");
const Theater = @import("../Theater.zig");

const testing = std.testing;

test "theater: starts in a seat behind the middle, facing the front" {
    var theater: Theater = try .init(testing.allocator, .{});
    defer theater.deinit(testing.allocator);
    try testing.expect(theater.seat != null);
    try testing.expect(theater.eye[1] > 1);
    const to = theater.axes();
    try testing.expect(to.ahead[1] < -0.5);
    try testing.expectApproxEqAbs(@as(f64, -1), to.right[0], 1e-9);
}

test "theater: dragging, walking and the walls" {
    var theater: Theater = try .init(testing.allocator, .{ .seats = .none });
    defer theater.deinit(testing.allocator);
    const pitch = theater.pitch;
    theater.look(-0.1, 0.1);
    try testing.expect(theater.heading > 0 and theater.pitch > pitch);
    theater.heading = 90;
    theater.walk(1, 1, 0, 0);
    // The audience's right is -x.
    try testing.expectApproxEqAbs(@as(f64, -2.5), theater.eye[0], 1e-6);
    theater.walk(100, 1, 0, 0);
    try testing.expect(theater.eye[0] > -7.5);
}

test "theater: back to the first view" {
    var theater: Theater = try .init(testing.allocator, .{});
    defer theater.deinit(testing.allocator);
    const first = theater;
    theater.look(-0.3, 0.2);
    theater.zoom(5);
    theater.walk(1, 1, 1, 0);
    try testing.expect(theater.seat == null and theater.view != first.view);
    theater.reset();
    try testing.expectEqual(first.seat, theater.seat);
    try testing.expectEqual(first.eye, theater.eye);
    try testing.expectEqual([3]f64{ first.heading, first.pitch, first.view }, [3]f64{ theater.heading, theater.pitch, theater.view });
}

test "theater: a click takes a seat or walks" {
    var theater: Theater = try .init(testing.allocator, .{ .seats = .rings, .tilt = 10 });
    defer theater.deinit(testing.allocator);
    // Look at the middle of another seat.
    const seat = theater.seats.items[3];
    const dx = seat.x - theater.eye[0];
    const dy = seat.y - theater.eye[1];
    const dz = theater.floorAt(seat.y) + 0.65 - theater.eye[2];
    theater.heading = std.math.radiansToDegrees(std.math.atan2(-dx, -dy));
    theater.pitch = std.math.radiansToDegrees(std.math.atan2(dz, std.math.hypot(dx, dy)));
    const before = theater.seat;
    try testing.expect(theater.click(0, 0, 1.5));
    try testing.expect(theater.seat != null and theater.seat != before);
    theater.pitch = -89;
    theater.heading = 0;
    const height = theater.eye[2];
    try testing.expect(theater.click(0, 0, 1.5));
    try testing.expect(theater.seat == null and theater.eye[2] > height);
    theater.pitch = 60;
    try testing.expect(!theater.click(0, 0, 1.5));
}
