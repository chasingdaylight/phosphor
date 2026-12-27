const std = @import("std");
const Stage = @import("../Stage.zig");
const vec = @import("../../render/vec.zig");

const testing = std.testing;

fn expectPlace(want: vec.Vec, stage: *const Stage, body: u32, within: f64) !void {
    for (want, stage.bodies.items[body].values.get(.position)) |a, b| try testing.expectApproxEqAbs(a, b, within);
}

test "tour: one place is gone to with a soft start and stop" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    try stage.tourTo(Stage.observer, stage.newTour(), .{ 8, 0, 0 }, false, 4);
    stage.advance(1);
    try expectPlace(.{ 8 * 0.15625, 0, 0 }, &stage, Stage.observer, 1e-9);
    stage.advance(2);
    try expectPlace(.{ 4, 0, 0 }, &stage, Stage.observer, 1e-9);
    try testing.expect(stage.busy());
    stage.advance(4);
    try expectPlace(.{ 8, 0, 0 }, &stage, Stage.observer, 1e-9);
    try testing.expect(!stage.busy());
}

test "tour: it is at each place in time, and has no corners" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    // On the way already when it begins.
    try stage.set(Stage.observer, .position, .{ 10, 0, 0 }, false, 5);
    stage.advance(1);
    const number = stage.newTour();
    const places = [_]vec.Vec{ .{ 6, 0, 0 }, .{ 8, 3, 0 }, .{ 8, 3, 0 }, .{ 0, 3, 1 } };
    const times = [_]f64{ 3, 4, 5, 9 };
    for (places, times) |place, time| try stage.tourTo(Stage.observer, number, place, false, time);
    var before: vec.Vec = .{ 2.0 / 60.0, 0, 0 };
    var last = stage.bodies.items[Stage.observer].values.get(.position);
    for (61..9 * 60 + 1) |i| {
        const time = @as(f64, @floatFromInt(i)) / 60;
        stage.advance(time);
        const place = stage.bodies.items[Stage.observer].values.get(.position);
        const step = vec.sub(place, last);
        try testing.expect(vec.length(vec.sub(step, before)) < 0.02);
        last, before = .{ place, step };
        for (places, times) |want, at| if (time == at) try expectPlace(want, &stage, Stage.observer, 1e-6);
    }
}

test "tour: a goto ends it, and the next tour goes on from there" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    const first = stage.newTour();
    try stage.tourTo(Stage.observer, first, .{ 4, 0, 0 }, false, 2);
    try stage.tourTo(Stage.observer, first, .{ 0, 2, 0 }, true, 4);
    stage.advance(2);
    try expectPlace(.{ 4, 0, 0 }, &stage, Stage.observer, 1e-9);
    try stage.tourTo(Stage.observer, stage.newTour(), .{ 5, 5, 5 }, false, 3);
    try testing.expectEqual(1, stage.tours.items.len);
    stage.advance(3);
    try expectPlace(.{ 5, 5, 5 }, &stage, Stage.observer, 1e-9);
    try stage.tourTo(Stage.observer, stage.newTour(), .{ 0, 0, 0 }, false, 9);
    try stage.set(Stage.observer, .position, .{ 1, 1, 1 }, false, null);
    stage.advance(9);
    try expectPlace(.{ 1, 1, 1 }, &stage, Stage.observer, 0);
}
