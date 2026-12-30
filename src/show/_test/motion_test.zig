const std = @import("std");
const attitude_mod = @import("../attitude.zig");
const calendar = @import("../calendar.zig");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const Stage = @import("../Stage.zig");
const Bench = @import("Bench.zig");
const mat = @import("../../render/mat.zig");

const testing = std.testing;

fn expectNear(want: [3]f64, got: [3]f64) !void {
    for (want, got) |a, b| try testing.expectApproxEqAbs(a, b, 1e-6);
}

test "attitude: +x turns to its right ascension and declination" {
    const m = attitude_mod.toMatrix(.{ 90, 30, 0 });
    try expectNear(.{ 0, @cos(std.math.degreesToRadians(30.0)), 0.5 }, mat.apply(m, .{ 1, 0, 0 }));
    for (mat.mul(mat.transpose(m), m), mat.identity) |row, want| try expectNear(want, row);
}

test "attitude: angles survive the matrix, also at a pole" {
    try expectNear(.{ 40, -35, 170 }, attitude_mod.fromMatrix(attitude_mod.toMatrix(.{ 40, -35, 170 })));
    const pole = attitude_mod.toMatrix(.{ 20, 90, 30 });
    for (attitude_mod.toMatrix(attitude_mod.fromMatrix(pole)), pole) |row, want| try expectNear(want, row);
}

test "attitude: a relative roll is a change of heading; blends take the short way" {
    try expectNear(.{ 0, -35, 30 }, attitude_mod.turned(.{ 0, -35, 10 }, .{ 0, 0, 20 }));
    try expectNear(.{ 0, 0, 0 }, attitude_mod.blend(.{ -10, 0, 0 }, .{ 370, 0, 0 }, 0.5));
    const half = attitude_mod.toMatrix(attitude_mod.blend(.{ 0, 0, 0 }, .{ 180, 0, 0 }, 0.5));
    try testing.expectApproxEqAbs(@as(f64, 0), half[0][0], 1e-6);
}

test "calendar: Julian dates" {
    try testing.expectEqual(@as(f64, 2451544.5), calendar.julianDate(&.{ "jan", "1", "2000" }).?);
    try testing.expectApproxEqAbs(@as(f64, 2444928.764456), calendar.julianDate(&.{ "November", "20", "1981", "06:20:49" }).?, 1e-6);
    try testing.expectEqual(@as(f64, 2299160.5), calendar.julianDate(&.{ "oct", "15", "1582ad" }).?);
    try testing.expectEqual(@as(f64, 2299159.5), calendar.julianDate(&.{ "oct", "4", "1582" }).?);
    try testing.expectEqual(@as(f64, 1721057.5), calendar.julianDate(&.{ "jan", "1", "1", "bc" }).?);
    try testing.expect(calendar.julianDate(&.{ "now", "1", "2" }) == null);
}

test "parse: relative motion, face, blink and text" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const turn = (try parser.parse(try lex.split(a, "at rel 0 0 180/u +5"))).action.turn;
    try testing.expectEqual([3]f64{ 0, 0, 180 }, turn.by);
    const spin = (try parser.parse(try lex.split(a, "at rel r 20 0 0/o ring"))).action.set;
    try testing.expect(spin.prop == .turn_rate);
    const face = (try parser.parse(try lex.split(a, "face obj sun/o comet/roll 0"))).action.face;
    try testing.expectEqualStrings("sun", face.goal.object);
    try testing.expectEqual(0, face.roll.?.angle);
    const text = (try parser.parse(try lex.split(a, "adj t def char ' HELLO '"))).action.characters;
    try testing.expectEqualStrings(" HELLO ", text.text);
    const group = (try parser.parse(try lex.split(a, "set blink 2 0.5 0.25 0.1"))).action.blink_group;
    try testing.expectEqual(@as(f64, 0.25), group.on);
}

test "stage: a member follows the brightness of its parent until it has its own" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    const cup = try stage.declare("cup");
    const seat = try stage.declare("seat");
    try stage.addMember(cup, seat);
    try stage.set(cup, .brightness, .{ 40, 0, 0 }, false, null);
    try testing.expect(!stage.bodies.items[seat].own_brightness);
    // A fade of the member itself starts from what it had.
    try stage.set(seat, .brightness, .{ 100, 0, 0 }, false, 2);
    stage.advance(1);
    try testing.expectApproxEqAbs(@as(f64, 70), stage.bodies.items[seat].values.get(.brightness)[0], 1e-9);
}

test "stage: relative turns and drifts, facing and blinking" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    const rock = try stage.declare("rock");
    const goal = try stage.declare("goal");
    try stage.set(goal, .position, .{ 0, 10, 0 }, false, null);
    stage.face(rock, .{ .goal = .{ .body = goal }, .roll = null, .end = 0 });
    try expectNear(.{ 90, 0, 0 }, stage.bodies.items[rock].values.get(.attitude));
    try stage.set(rock, .slide_rate, .{ 2, 0, 0 }, false, null);
    stage.advance(3);
    try expectNear(.{ 0, 6, 0 }, stage.bodies.items[rock].values.get(.position));
    try stage.stop(rock, &.{ .position_rate, .slide_rate }, null);
    try stage.turn(rock, .{ 0, 0, 90 }, 5);
    stage.advance(4);
    try expectNear(.{ 90, 0, 45 }, stage.bodies.items[rock].values.get(.attitude));
    stage.advance(6);
    try expectNear(.{ 90, 0, 90 }, stage.bodies.items[rock].values.get(.attitude));
    try expectNear(.{ 0, 6, 0 }, stage.bodies.items[rock].values.get(.position));
    try stage.blinks.put(arena.allocator(), 1, .{ .period = 1, .on = 0.5, .offset = 0 });
    stage.bodies.items[rock].blink = 1;
    try testing.expect(!stage.blinkedOff(&stage.bodies.items[rock]));
    stage.advance(6.75);
    try testing.expect(stage.blinkedOff(&stage.bodies.items[rock]));
}

test "player: stop ends the other files, not the one that says it" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    player.holds = false;
    try player.playText("long", " dec g ship\n1:00 end\n");
    try player.playText("short", "1 stop\n adj ship bri 40\n9 end\n");
    try player.advance(2);
    try testing.expectEqual(@as(usize, 1), player.playingCount());
    try testing.expectEqual(@as(f64, 40), player.stage.bodies.items[player.stage.find("ship").?].values.get(.brightness)[0]);
    player.holds = true;
    try player.command("pause");
    try player.command("stop");
    try testing.expect(!player.paused);
    try testing.expectEqual(@as(usize, 0), player.playingCount());
}

test "attitude: one given later ends a spin, one given with it does not" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("attitude inertial rate 0 8 0");
    try bench.player.advance(1);
    try bench.typeLine("attitude inertial 6 45 0");
    try bench.player.advance(3);
    // Hours are kept as degrees.
    try testing.expectEqual([3]f64{ 90, 45, 0 }, bench.get("", .attitude));
    try testing.expectEqual([3]f64{ 0, 0, 0 }, bench.get("", .attitude_rate));

    try bench.typeLine("attitude inertial rate 0 0 20");
    try bench.typeLine("attitude inertial 3 0 0");
    try bench.player.advance(4);
    try testing.expectEqual([3]f64{ 0, 0, 20 }, bench.get("", .attitude_rate));
    try testing.expectApproxEqAbs(20, bench.get("", .attitude)[2], 1e-6);
}

test "goto: a place given later ends a drift, one given with it does not" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("goto cartesian rate 1 0 0");
    try bench.player.advance(1);
    try bench.typeLine("goto cartesian 5 5 5");
    try bench.player.advance(3);
    try testing.expectEqual([3]f64{ 5, 5, 5 }, bench.get("", .position));
    try testing.expectEqual([3]f64{ 0, 0, 0 }, bench.get("", .position_rate));

    try bench.typeLine("goto cartesian rate 0 0 2");
    try bench.typeLine("goto cartesian 1 1 1");
    try bench.player.advance(4);
    try testing.expectEqual([3]f64{ 0, 0, 2 }, bench.get("", .position_rate));
    try testing.expectApproxEqAbs(3, bench.get("", .position)[2], 1e-6);
}
