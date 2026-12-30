const std = @import("std");
const Bench = @import("../../_test/Bench.zig");
const Dials = @import("../Dials.zig");
const text = @import("../text.zig");
const variables = @import("../variable.zig");
const physical = @import("../../../constants/physical.zig");
const dials_constants = @import("../../../constants/dials.zig");

const testing = std.testing;

fn dialsOf(bench: *Bench) *Dials {
    return &bench.player.devices.dials;
}

fn turn(bench: *Bench, index: usize, turns: f64) !void {
    const dials = dialsOf(bench);
    const stage = &bench.player.stage;
    try testing.expect(try dials.turn(stage, index, turns, dials.perTurn(stage, index)));
}

test "dials: each command and its columns" {
    const Case = struct { []const []const u8, variables.Column };
    for ([_]Case{
        .{ &.{ "at", "in" }, .{ .attitude_ra, .attitude_dec, .attitude_heading, .none } },
        .{ &.{ "att", "in", "r" }, .{ .attitude_rate_ra, .attitude_rate_dec, .attitude_rate_heading, .none } },
        .{ &.{ "attitude", "iner", "rate" }, .{ .attitude_rate_ra, .attitude_rate_dec, .attitude_rate_heading, .none } },
        .{ &.{ "g", "c" }, .{ .position_x, .position_y, .position_z, .none } },
        .{ &.{"back"}, .{ .backaway, .none, .none, .none } },
        .{ &.{"dat"}, .{ .date, .none, .none, .none } },
        .{ &.{ "adj", "bri" }, .{ .brightness, .none, .none, .none } },
        .{ &.{ "adj", "vectors" }, .{ .scale_x, .scale_y, .scale_z, .none } },
    }) |case| try testing.expectEqual(case[1], variables.ofCommand(case[0]).?);
    try testing.expectEqual(null, variables.ofCommand(&.{ "draw", "stellar" }));
}

test "dials: a column keeps its command for another object, and its scale" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const dials = dialsOf(&bench);
    try bench.typeLine("declare global one");
    try bench.typeLine("dials 1 scale 20");
    try bench.typeLine("dials 1 goto cartesian");
    try testing.expectEqual(null, dials.dials[1].object);
    try bench.typeLine("dials 1 /o one");
    try testing.expectEqual(.position_y, dials.dials[1].variable);
    try testing.expectEqualStrings("one", dials.dials[1].object.?.name);
    try testing.expectEqual(.attitude_rate_dec, dials.dials[5].variable);
    try turn(&bench, 1, 0.5);
    try testing.expectEqual([3]f64{ 0, 10, 0 }, bench.get("one", .position));
    try bench.expectNoNotes();
    // It is about the observer again, and home.
    try testing.expect(dials.dials[1].angle == 0.5);
    try bench.typeLine("dials 1");
    try testing.expectEqual(null, dials.dials[1].object);
    try testing.expectEqual(0, dials.dials[1].angle);
    try bench.typeLine("dials 3 at in");
    try testing.expectEqual(1, bench.player.notes.count());
}

test "dials: turning moves a change in progress over" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("dials 1 at in");
    try bench.typeLine("attitude inertial 2 0 0 /until +10");
    try bench.player.advance(5);
    try testing.expectApproxEqAbs(15, bench.get("", .attitude)[0], 1e-9);
    try testing.expect(try dialsOf(&bench).turn(stage, 0, 0.1, 100));
    try testing.expectApproxEqAbs(25, bench.get("", .attitude)[0], 1e-9);
    try bench.player.advance(7.5);
    try testing.expectApproxEqAbs(32.5, bench.get("", .attitude)[0], 1e-9);
    try bench.player.advance(20);
    try testing.expectApproxEqAbs(40, bench.get("", .attitude)[0], 1e-9);
}

test "dials: turning during a relative turn, and while facing" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("dials 1 at in");
    try bench.typeLine("attitude inertial 1 10 5");
    try bench.typeLine("attitude relative 0 0 40 /until +10");
    try bench.player.advance(5);
    const before = bench.get("", .attitude);
    try testing.expect(try dialsOf(&bench).turn(stage, 1, 0.1, 100));
    try bench.player.advance(5 + 1e-6);
    try testing.expectApproxEqAbs(before[1] + 10, bench.get("", .attitude)[1], 1e-3);
    try testing.expectApproxEqAbs(before[2], bench.get("", .attitude)[2], 1e-3);

    try bench.typeLine("face cartesian 0 1 0");
    try testing.expect(try dialsOf(&bench).turn(stage, 2, 0.1, 100));
    try testing.expect(stage.bodies.items[0].facing != null);
    try testing.expect(try dialsOf(&bench).turn(stage, 0, 0.1, 100));
    try testing.expect(stage.bodies.items[0].facing == null);
}

test "dials: the date moves the planets, also in a pause" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("dials 2 date");
    try bench.typeLine("body mars rendering dot");
    try bench.typeLine("pause");
    const before = bench.get("mars", .position);
    const date = bench.date();
    try turn(&bench, 4, 2);
    try testing.expectEqual(date + 2 * dials_constants.days, bench.date());
    try testing.expect(before[0] != bench.get("mars", .position)[0]);
    try testing.expect(try dialsOf(&bench).set(stage, 4, 2451545));
    try testing.expectEqual(2451545, bench.date());
}

test "dials: off, without an object, home at a reset" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const dials = dialsOf(&bench);
    const stage = &bench.player.stage;
    try bench.typeLine("dials off");
    try testing.expect(!try dials.turn(stage, 0, 1, 90));
    try bench.typeLine("dials on");
    try turn(&bench, 0, 0.25);
    try testing.expectEqual(0.25, dials.dials[0].angle);
    try bench.typeLine("reset");
    try testing.expectEqual(0, dials.dials[0].angle);
    dials.choose(0, .scale, .{ .name = "gone", .scope = 0 });
    try testing.expectEqual(null, dials.read(stage, 0));
    dials.choose(0, .backaway, null);
    try testing.expectEqual(0, dials.read(stage, 0).?);
    dials.choose(0, .brightness, null);
    try turn(&bench, 0, -0.25);
    try testing.expectEqual(75, dials.read(stage, 0).?);
    try turn(&bench, 0, -2);
    try testing.expectEqual(0, dials.read(stage, 0).?);
}

test "dials: a position by its direction" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const dials = dialsOf(&bench);
    const stage = &bench.player.stage;
    try bench.typeLine("goto cartesian 10 0 0");
    try bench.typeLine("dials 1 goto spherical");
    try testing.expect(try dials.set(stage, 0, 90));
    try testing.expectApproxEqAbs(10, bench.get("", .position)[1], 1e-9);
    try testing.expect(try dials.set(stage, 2, 4));
    try testing.expectApproxEqAbs(4, bench.get("", .position)[1], 1e-9);
}

test "dials: numbers to text and back" {
    var buffer: text.Buffer = undefined;
    try testing.expectEqualStrings("2.000000", text.write(&buffer, .hours, 390, .short));
    try testing.expectEqualStrings("-10.00000", text.write(&buffer, .degrees, 350, .short));
    try testing.expectEqualStrings("2451545.00000", text.write(&buffer, .date, 2451545, .short));
    try testing.expectEqualStrings("0.000000 ly", text.write(&buffer, .distance, 0, .short));
    const unit = physical.astronomical_unit / physical.light_year;
    try testing.expectEqualStrings("8.000000 au", text.write(&buffer, .distance, 8 * unit, .short));
    for ([_]variables.Unit{ .hours, .degrees, .hours_rate, .degrees_rate, .distance, .percent, .date, .days_rate, .number }) |kind| {
        for ([_]f64{ 1.0 / 3.0, 1e-7, 123.456789012345, 7.5e17 }) |number| {
            if (number > 180 and (kind == .hours or kind == .degrees)) continue;
            if (number < 1e-4 and kind != .distance and kind != .number) continue;
            const found = text.parse(kind, text.write(&buffer, kind, number, .exact)).?;
            try testing.expectApproxEqRel(number, found, 1e-12);
        }
    }
    try testing.expectEqual(255.0625, text.parse(.hours, "17:00:15").?);
    try testing.expectEqual(2451545, text.parse(.date, "January 1, 2000 12:00").?);
    try testing.expectEqual(null, text.parse(.distance, "8 parsecs"));
    try testing.expectEqual(null, text.parse(.degrees, ""));
    try testing.expectEqual(null, text.parse(.number, "nan"));
}
