const std = @import("std");
const Steering = @import("../Steering.zig");
const Theater = @import("../Theater.zig");

const testing = std.testing;

test "steering: Z and C zoom in and out, without leaving the seat" {
    const gpa = testing.allocator;
    var theater: Theater = try .init(gpa, .{});
    defer theater.deinit(gpa);
    const first = theater.visitor();
    var held: [256]bool = @splat(false);
    held['Z'] = true;
    Steering.walk(&theater, &held, 0.05);
    try testing.expect(theater.view < first.view and theater.seat != null);
    try testing.expectEqual(first.eye, theater.eye);
    held['Z'] = false;
    held['C'] = true;
    Steering.walk(&theater, &held, 0.05);
    try testing.expectApproxEqAbs(first.view, theater.view, 1e-9);
}

test "steering: a drag turns the view, and a click goes to a place" {
    const gpa = testing.allocator;
    var theater: Theater = try .init(gpa, .{});
    defer theater.deinit(gpa);
    var steering: Steering = .{};
    const eye = theater.eye;
    steering.move(&theater, 50, 50, 400);
    try testing.expectEqual(0, theater.heading);
    steering.press(100, 100);
    steering.move(&theater, 60, 100, 400);
    steering.release(&theater, 600, 400);
    try testing.expect(theater.heading > 0);
    try testing.expectEqual(eye, theater.eye);
    theater.reset();
    theater.pitch = -40;
    steering.press(300, 390);
    steering.release(&theater, 600, 400);
    try testing.expect(!std.meta.eql(eye, theater.eye));
}
