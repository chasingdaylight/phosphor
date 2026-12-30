const std = @import("std");
const Bench = @import("Bench.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");

const testing = std.testing;

test "declare local: each file has its own" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.show("one",
        \\0:00 declare local ship
        \\ adjust ship brightness 10
        \\ declare global port
        \\0:01 adjust ship brightness 20 /until +5
        \\0:02 end
    );
    try bench.show("two",
        \\0:00 declare local ship
        \\ adjust ship brightness 70
        \\ adjust port brightness 5
        \\9:00 end
    );
    try bench.player.advance(1);
    try testing.expectEqual(10, stage.bodies.items[stage.findOf("ship", 1).?].values.get(.brightness)[0]);
    try testing.expectEqual(70, stage.bodies.items[stage.findOf("ship", 2).?].values.get(.brightness)[0]);
    try testing.expectEqual(5, bench.get("port", .brightness)[0]);
    // Live commands know neither.
    try testing.expect(stage.find("ship") == null);
    try bench.expectReply("show globals", "globals: port");
    try bench.expectReply("show locals", "locals: ship ship");
    // It has ended, but its last change goes on.
    try bench.player.advance(5.5);
    try testing.expectApproxEqAbs(19, stage.bodies.items[stage.findOf("ship", 1).?].values.get(.brightness)[0], 1e-6);
    try bench.player.advance(6.5);
    try testing.expect(stage.findOf("ship", 1) == null);
    try testing.expect(stage.findOf("ship", 2) != null);
    // The place is free for the next object.
    const places = stage.bodies.items.len;
    try bench.typeLine("declare global next");
    try testing.expectEqual(places, stage.bodies.items.len);
    try bench.typeLine("stop");
    try bench.player.advance(7);
    try testing.expect(stage.findOf("ship", 2) == null);
    try testing.expect(stage.find("port") != null);
}

test "declare local: what is gone is in no group and faced by nobody" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("declare global group");
    try bench.show("one",
        \\0:00 declare local part
        \\ adjust group membership add part
        \\ face object part /object group
        \\0:01 end
    );
    try bench.player.advance(0.5);
    const group = &stage.bodies.items[stage.find("group").?];
    try testing.expectEqual(1, group.members.items.len);
    try testing.expect(group.facing != null);
    try bench.player.advance(1.5);
    try testing.expectEqual(0, group.members.items.len);
    try testing.expect(group.facing == null);
}

test "save: once, from a reset of everything" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][]const u8{
        "declare global a",        "declare global b",  "adjust a brightness 10", "adjust b brightness 10",
        "attitude inertial 1 2 3", "set brightness 50", "save a",                 "save",
        "reset",
    }) |line| try bench.typeLine(line);
    try testing.expectEqual(10, bench.get("a", .brightness)[0]);
    try testing.expectEqual(100, bench.get("b", .brightness)[0]);
    try testing.expectEqual([3]f64{ 15, 2, 3 }, bench.get("", .attitude));
    try testing.expectEqual(100, bench.get("", .brightness)[0]);
    try bench.typeLine("reset");
    try testing.expectEqual(100, bench.get("a", .brightness)[0]);
    try testing.expectEqual([3]f64{ 0, 0, 0 }, bench.get("", .attitude));
}

test "reset: the deep sky objects of the Digistar file" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    try testing.expect(try player.play("/digistar/bin/reset", player.whereLive(), 1));
    try testing.expect(!try player.play("/digistar/bin/restart", player.whereLive(), 1));
    try player.advance(0.1);
    try bench.expectNoNotes();
    try testing.expectEqual(65, bench.get("milkyway", .brightness)[0]);
    const stage = &player.stage;
    try testing.expectEqual(0, stage.bodies.items[stage.find("milkyway").?].focus);
    try testing.expectEqual(3, stage.bodies.items[stage.find("m44").?].members.items.len);
    for (stage.bodies.items) |body| try testing.expect(body.draw_frame == null);
}

test "stars: bright from the start, and drawn by the show" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("adjust stars focus 3");
    const stage = &bench.player.stage;
    const stars = &stage.bodies.items[stage.find("stars").?];
    try testing.expectEqual(100, bench.get("stars", .brightness)[0]);
    try testing.expect(stars.draw_frame == null);
    try bench.typeLine("draw stellar stars");
    try testing.expect(stars.draw_frame == .stellar);
}

test "adjust: whole numbers, and depth without effect" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][]const u8{
        "declare global a",       "adjust a brightness 50.9", "adjust a animate -2.7",      "adjust a frame 3.99",
        "adjust a parameter 0.5", "set brightness 80.8",      "set brightness trails 20.5", "adjust a depth 2",
    }) |line| try bench.typeLine(line);
    try testing.expectEqual(50, bench.get("a", .brightness)[0]);
    try testing.expectEqual(-2, bench.get("a", .animate)[0]);
    try testing.expectEqual(3, bench.get("a", .frame)[0]);
    try testing.expectEqual(0.5, bench.get("a", .parameter)[0]);
    try testing.expectEqual(80, bench.get("", .brightness)[0]);
    try testing.expectEqual(20, bench.get("", .trails)[0]);
    // Nothing after `make` is read.
    try bench.typeLine("make nothing /par 5");
    try bench.expectNoNotes();
}

test "goto and face: a star comes before an object of its name" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("declare global sirius");
    try bench.typeLine("goto cartesian 0 0 50 /object sirius");
    try bench.typeLine("goto object sirius");
    const star = (try bench.library.starTable()).find("sirius").?;
    try testing.expectEqual(star.place, bench.get("", .position));
    // Everything else is the object.
    try testing.expectEqual(50, bench.get("sirius", .position)[2]);
    try bench.typeLine("declare global ship");
    try bench.typeLine("goto cartesian 0 0 7 /object ship");
    try bench.typeLine("goto object ship");
    try testing.expectEqual(7, bench.get("", .position)[2]);
}
