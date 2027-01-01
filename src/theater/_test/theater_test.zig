const std = @import("std");
const Theater = @import("../Theater.zig");
const Settings = @import("../Settings.zig");
const pit = @import("../../constants/pit.zig");
const console = @import("../../constants/console.zig");

const testing = std.testing;

test "theater: starts behind the middle, facing the front" {
    var theater: Theater = try .init(testing.allocator, .{});
    defer theater.deinit(testing.allocator);
    try testing.expect(theater.seat != null);
    try testing.expect(theater.eye[1] > 1);
    const to = theater.axes();
    try testing.expect(to.ahead[1] < -0.5);
    try testing.expectApproxEqAbs(@as(f64, -1), to.right[0], 1e-9);
}

test "theater: at the desk, the front of the springline is near the lower edge" {
    var theater: Theater = try .init(testing.allocator, .{ .tilt = 10 });
    defer theater.deinit(testing.allocator);
    try testing.expect(theater.hasDesk());
    const tilt = std.math.degreesToRadians(10.0);
    const radius = theater.settings.radius();
    const rim: [2]f64 = .{ -radius * @cos(tilt), theater.settings.rim - radius * @sin(tilt) };
    const low = std.math.degreesToRadians(theater.pitch - theater.view / 2 + console.seat.below_rim);
    try testing.expectApproxEqAbs(@tan(low), (rim[1] - theater.eye[2]) / (theater.eye[1] - rim[0]), 1e-9);
}

test "theater: the room light is a fader, and the seats have a factor of their own" {
    const dim: Settings = .{ .dark = 50, .bright = 100 };
    try testing.expectApproxEqAbs(@as(f32, 0.0625), dim.roomLight(false)[0], 1e-6);
    try testing.expectEqual([2]f32{ 0, 1 }, dim.roomLight(true));
    var usual: Theater = try .init(testing.allocator, .{});
    defer usual.deinit(testing.allocator);
    var brighter: Theater = try .init(testing.allocator, .{ .reflectivity = 200 });
    defer brighter.deinit(testing.allocator);
    const blocks = usual.blocks.items;
    try testing.expectEqual(2 * blocks[0].tint[2], brighter.blocks.items[0].tint[2]);
    try testing.expectEqual(blocks[blocks.len - 1], brighter.blocks.items[blocks.len - 1]);
}

test "theater: 174 seats, none at the pit or in the aisles beside it" {
    var theater: Theater = try .init(testing.allocator, .{});
    defer theater.deinit(testing.allocator);
    // The last one is that of the operator.
    try testing.expectEqual(174 + 1, theater.seats.items.len);
    try testing.expectEqual(174, theater.seat);
    try testing.expect(theater.seesPreview());
    for (theater.seats.items) |seat| {
        const beside = @abs(seat.x) - pit.outer_half_width;
        try testing.expect(beside < 0 or beside > 1);
        try testing.expect(beside > 0 or @abs(seat.y) > pit.outer_half_depth);
    }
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

test "theater: the wall stops who walks into it" {
    for ([_]f64{ 0, 25 }) |tilt| {
        var theater: Theater = try .init(testing.allocator, .{ .seats = .none, .tilt = tilt });
        defer theater.deinit(testing.allocator);
        const start = theater.eye;
        const height = theater.eye[2] - theater.floorAt(theater.eye[1]);
        for ([_]f64{ 0, 60, 180, 270 }) |heading| {
            theater.eye = start;
            theater.heading = heading;
            for (0..600) |_| theater.walk(1.0 / 60.0, 1, 0, 0);
            const stopped = theater.eye;
            // Also at an angle.
            for (0..600) |_| theater.walk(1.0 / 60.0, 1, 0.3, 0);
            for (stopped, theater.eye) |before, now| try testing.expectApproxEqAbs(before, now, 1e-6);
            try testing.expectApproxEqAbs(height, theater.eye[2] - theater.floorAt(theater.eye[1]), 1e-6);
        }
        // Beside the wall, up is only up.
        const beside = theater.eye;
        for (0..600) |_| theater.walk(1.0 / 60.0, 0, 0, 1);
        try testing.expect(theater.eye[2] > beside[2]);
        try testing.expectEqual(beside[0..2].*, theater.eye[0..2].*);
    }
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

test "theater: the house lights outshine the cove lights" {
    const settings: Settings = .{ .cove_red = 0, .cove_green = 255 };
    try testing.expectEqual([3]f32{ 0, 0, 0 }, settings.coveLight(1, true));
    const light = settings.coveLight(0.5, false);
    try testing.expectEqual(0, light[0]);
    try testing.expectApproxEqAbs(0.5, light[1], 1e-6);
}
