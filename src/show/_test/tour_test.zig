const std = @import("std");
const Stage = @import("../Stage.zig");
const vec = @import("../../render/vec.zig");

const testing = std.testing;

fn expectPlace(want: vec.Vec, stage: *const Stage, body: u32, within: f64) !void {
    for (want, stage.bodies.items[body].values.get(.position)) |a, b| try testing.expectApproxEqAbs(a, b, within);
}

test "tour: one place is gone to with a soft start, and reached at speed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    try stage.tourTo(Stage.observer, 1, .{ 8, 0, 0 }, false, 4);
    stage.advance(1);
    try expectPlace(.{ 8 * 0.0859375, 0, 0 }, &stage, Stage.observer, 1e-9);
    stage.advance(2);
    try expectPlace(.{ 2.5, 0, 0 }, &stage, Stage.observer, 1e-9);
    try testing.expect(stage.busy());
    stage.advance(4);
    try expectPlace(.{ 8, 0, 0 }, &stage, Stage.observer, 1e-9);
    try testing.expect(!stage.busy());
}

test "tour: it is at each place in time, and has no corners" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    // Already moving when it begins.
    try stage.set(Stage.observer, .position, .{ 10, 0, 0 }, false, 5);
    stage.advance(1);
    const number = 2;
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

test "tour: a long straight piece beside short ones hardly bulges" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    // As in a tunnel: down to its mouth, through it, and up again.
    const places = [_]vec.Vec{ .{ 0, -30, 60 }, .{ 0, 0, 120 }, .{ 0, 0, 550 }, .{ 0, -14, 610 }, .{ 0, -40, 650 } };
    const times = [_]f64{ 1, 2, 6, 7, 8 };
    for (places, times) |place, time| try stage.tourTo(Stage.observer, 1, place, false, time);
    // A plain cubic spline bulges by 42.
    var max_offset: f64 = 0;
    for (2 * 60..6 * 60) |i| {
        stage.advance(@as(f64, @floatFromInt(i)) / 60);
        max_offset = @max(max_offset, @abs(stage.bodies.items[Stage.observer].values.get(.position)[1]));
    }
    try testing.expectApproxEqAbs(9.18, max_offset, 0.01);
}

test "tour: a goto ends it, and the next tour goes on from there" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    const first = 3;
    try stage.tourTo(Stage.observer, first, .{ 4, 0, 0 }, false, 2);
    try stage.tourTo(Stage.observer, first, .{ 0, 2, 0 }, true, 4);
    stage.advance(2);
    try expectPlace(.{ 4, 0, 0 }, &stage, Stage.observer, 1e-9);
    try stage.tourTo(Stage.observer, 4, .{ 5, 5, 5 }, false, 3);
    try testing.expectEqual(1, stage.tours.items.len);
    stage.advance(3);
    try expectPlace(.{ 5, 5, 5 }, &stage, Stage.observer, 1e-9);
    try stage.tourTo(Stage.observer, 5, .{ 0, 0, 0 }, false, 9);
    try stage.set(Stage.observer, .position, .{ 1, 1, 1 }, false, null);
    stage.advance(9);
    try expectPlace(.{ 1, 1, 1 }, &stage, Stage.observer, 0);
}
