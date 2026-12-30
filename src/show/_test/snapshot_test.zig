const std = @import("std");
const Bench = @import("Bench.zig");
const Player = @import("../Player.zig");
const Snapshot = @import("../Snapshot.zig");
const Stage = @import("../Stage.zig");
const returning = @import("returning.zig");

const testing = std.testing;
const expectReturns = returning.expectReturns;

fn busy(player: *const Player) !void {
    try testing.expect(player.stage.busy());
}

test "snapshot: gradual changes, with objects and commands typed by the operator" {
    try expectReturns(.{ .steps = &.{
        .{ .enter = "declare global ship" },
        .{ .enter = "draw stellar ship" },
        .{ .enter = "adjust ship brightness 20" },
        .{ .enter = "date now" },
        .{ .show = .{ .name = "gradual", .text =
        \\0:00 goto cartesian 1 2 3 /object ship /until +6
        \\ adjust ship brightness 90 /until +8
        \\ attitude relative 90 0 0 /until +5
        \\ face cartesian 4 5 6 /object ship /until +4
        \\ goto relative rate 1 0 0
        \\ attitude inertial rate 0 8 0
        \\ date rate 3
        \\0:03 goto stop /until +2
        \\ show message 'halfway'
        \\ adjust nobody brightness 5
        \\0:09 end
        } },
        .{ .pass = 2 },
        .{ .expect = busy },
        .{ .pass = 2 },
        .{ .enter = "adjust ship brightness 10 /until +3" },
        .{ .enter = "date today 21:30 /until +2" },
        .{ .pass = 1.5 },
        .{ .enter = "show globals" },
        .{ .pass = 5 },
    } });
}

fn touring(player: *const Player) !void {
    try testing.expectEqual(1, player.stage.tours.items.len);
    try testing.expect(player.stage.tours.items[0].stops.items.len >= 3);
}

test "snapshot: a tour in progress" {
    try expectReturns(.{ .steps = &.{
        .{ .enter = "goto cartesian 10 0 0 /until +5" },
        .{ .pass = 1 },
        .{ .show = .{ .name = "tour", .text =
        \\0:00 tour begin
        \\ goto cartesian 0 0 5 /until +3
        \\ goto relative 0 1 0 /until +6
        \\ goto cartesian 4 4 4 /until +9
        \\ tour end
        \\0:10 end
        } },
        .{ .pass = 2 },
        .{ .expect = touring },
        .{ .pass = 5 },
        .{ .enter = "goto cartesian 1 1 1 /until +1" },
        .{ .pass = 3 },
    } });
}

const main_file =
    \\0:00 declare global tree
    \\ play part
    \\ play /digistar/bin/reset
    \\0:01 adjust tree brightness 30 /until +4
    \\0:02 play part
    \\0:08 end
    \\
;

const part_file =
    \\0:00 declare local leaf
    \\ draw stellar leaf
    \\ adjust leaf brightness 70 /until +3
    \\ adjust tree brightness 50 /until +2
    \\ adjust nobody brightness 5
    \\0:01 end
    \\
;

fn twoLeaves(player: *const Player) !void {
    try testing.expect(player.stage.findOf("leaf", 2) != null);
    try testing.expect(player.stage.findOf("leaf", 4) != null);
    try testing.expectEqual(2, player.notes.get("unknown object: nobody").?);
}

test "snapshot: a file that plays other files" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "main.sfa", .data = main_file });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "part.sfa", .data = part_file });
    var space: [64]u8 = undefined;
    try expectReturns(.{ .root = try std.mem.print(&space, ".zig-cache/tmp/{s}", .{tmp.sub_path}), .steps = &.{
        .{ .play = "main" },
        .{ .pass = 0.5 },
        .{ .pass = 2 },
        .{ .expect = twoLeaves },
        .{ .pass = 3 },
        .{ .enter = "stop" },
        .{ .pass = 4 },
    } });
}

fn pausedForTime(player: *const Player) !void {
    try testing.expect(player.paused and player.pause_left != null);
}

fn waiting(player: *const Player) !void {
    try testing.expect(player.runners.items[1].wait_until != null);
}

fn heldPaused(player: *const Player) !void {
    try testing.expect(player.waitsForOperator());
}

test "snapshot: pauses, waiting for a time code, and steps while paused" {
    try expectReturns(.{ .steps = &.{
        .{ .show = .{ .name = "waits", .text =
        \\0:00 declare global a
        \\0:01 pause 2
        \\0:02 adjust a brightness 30 /until +2
        \\0:03 synchronize 10:00
        \\0:04 synchronize 10:05 /wait
        \\0:05 adjust a brightness 60 /until +3
        \\0:06 pause
        \\0:07 adjust a brightness 80
        \\0:09 end
        } },
        .{ .pass = 1.5 },
        .{ .expect = pausedForTime },
        .{ .pass = 5 },
        .{ .expect = waiting },
        .{ .pass = 7 },
        .{ .expect = heldPaused },
        .step,
        .step,
        .{ .enter = "continue" },
        .{ .pass = 4 },
    } });
}

fn saved(player: *const Player) !void {
    const stage = &player.stage;
    try testing.expectEqual(40, stage.bodies.items[stage.find("ship").?].values.get(.brightness)[0]);
    try testing.expectEqual(100, stage.bodies.items[stage.find("boat").?].values.get(.brightness)[0]);
}

test "snapshot: a reset, with saved objects" {
    try expectReturns(.{ .steps = &.{
        .{ .enter = "declare global ship" },
        .{ .enter = "draw stellar ship" },
        .{ .enter = "adjust ship brightness 40" },
        .{ .enter = "declare global boat" },
        .{ .enter = "draw stellar boat" },
        .{ .enter = "adjust boat brightness 5" },
        .{ .enter = "goto cartesian 1 0 0 /object boat /until +9" },
        .{ .enter = "date rate 5" },
        .{ .pass = 1 },
        .{ .enter = "save ship" },
        .{ .pass = 0.5 },
        .{ .enter = "reset" },
        .{ .expect = saved },
        .{ .pass = 1 },
        .{ .enter = "adjust ship brightness 70 /until +4" },
        .{ .enter = "save" },
        .{ .enter = "goto cartesian 0 3 0 /until +4" },
        .{ .pass = 1 },
        .{ .enter = "reset" },
        .{ .pass = 2 },
    } });
}

test "snapshot: blinking, the strobe, the lights, and the lens cover" {
    try expectReturns(.{ .steps = &.{
        .{ .enter = "declare global lamp" },
        .{ .enter = "draw stellar lamp" },
        .{ .enter = "set blink 2 1 0.5 0" },
        .{ .enter = "adjust lamp blink 2" },
        .{ .enter = "lights strobe" },
        .{ .enter = "lights cove on" },
        .{ .enter = "projector lenscover close" },
        .{ .pass = 0.4 },
        .{ .room = .strobe },
        .{ .pass = 0.2 },
        .{ .room = .cove },
        .{ .room = .house },
        .{ .enter = "set blink 2 0.5 0.1 0.2" },
        .{ .pass = 1 },
        .{ .enter = "projector lenscover open" },
        .{ .enter = "projector beam off" },
        .{ .enter = "lights status" },
        .{ .pass = 3 },
    } });
}

fn trailed(player: *const Player) !void {
    const stage = &player.stage;
    try testing.expect(stage.bodies.items[stage.find("mars").?].trail.?.count > 2);
    try testing.expect(stage.date_step != null);
}

test "snapshot: trails and a date that steps" {
    try expectReturns(.{ .steps = &.{
        .{ .enter = "date 2451545" },
        .{ .enter = "goto object earth" },
        .{ .enter = "body mars rendering dot" },
        .{ .enter = "body mars trail on" },
        .{ .enter = "body jupiter trail on" },
        .{ .enter = "date step 2 days /clock 0.25" },
        .{ .pass = 3 },
        .{ .expect = trailed },
        .{ .enter = "body jupiter trail off" },
        .{ .enter = "body saturn trail on" },
        .{ .pass = 1 },
        .{ .enter = "date rate 20" },
        .{ .pass = 2 },
        .{ .enter = "date step 1y" },
        .{ .pass = 1 },
    } });
}

fn programmed(player: *const Player) !void {
    try testing.expectEqual(8, player.box.buttons.count());
    try testing.expectEqualStrings("ship", player.devices.dials.dials[0].object.?.name);
}

test "snapshot: buttons and dials that a show sets" {
    try expectReturns(.{ .steps = &.{
        .{ .show = .{ .name = "box", .text =
        \\0:00 declare global ship
        \\ buttons 1 1 label 'Ship'
        \\ buttons 1 2 object ship
        \\ buttons 1 3 body mars trail
        \\ buttons 1 4 pause
        \\ buttons 1 5 play /digistar/bin/reset
        \\ buttons 1 6 body mars orrery
        \\ buttons 2 1 level 1
        \\ buttons 2 2 body moon
        \\ dials 1 attitude inertial /object ship
        \\ dials 2 scale 5
        \\0:02 adjust ship brightness 30 /until +5
        \\0:08 end
        } },
        .{ .pass = 1 },
        .{ .expect = programmed },
        .{ .press = 2 },
        .{ .press = 3 },
        .{ .press = 6 },
        .{ .dial = .{ .index = 0, .turns = 0.1 } },
        .{ .dial = .{ .index = 5, .turns = -0.3 } },
        .{ .pass = 1 },
        .{ .press = 4 },
        .{ .pass = 1 },
        .{ .press = 16 },
        .{ .press = 2 },
        .{ .press = 1 },
        .{ .press = 5 },
        .{ .press = 4 },
        .{ .pass = 2 },
        .{ .press = 6 },
        .{ .enter = "buttons all clear" },
        .{ .pass = 1 },
    } });
}

fn runningFast(player: *const Player) !void {
    try testing.expect(player.fast_run != null);
}

test "snapshot: a show run fast, and the built-in show file" {
    try expectReturns(.{ .steps = &.{
        .{ .play = "/digistar/bin/reset" },
        .{ .enter = "set update 100" },
        .{ .enter = "set advance 1" },
        .{ .enter = "draw stellar milkyway" },
        .{ .enter = "adjust milkyway brightness 5 /until +40" },
        .{ .enter = "advance 0:30 /pause" },
        .{ .pass = 1 },
        .{ .expect = runningFast },
        .{ .pass = 3 },
        .{ .enter = "continue" },
        .{ .pass = 1 },
    } });
}

fn takeAndDrop(gpa: std.mem.Allocator, player: *const Player) !void {
    var snapshot: Snapshot = try .take(gpa, player);
    snapshot.deinit(gpa);
}

test "snapshot: it owns its copies, and a failed one leaves nothing behind" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    for ([_][]const u8{
        "declare global group", "declare global part",    "adjust group membership add part",        "body mars trail on",
        "buttons 1 2 pause",    "set blink 2 1 0.5 0",    "goto cartesian 1 2 3 /until +4",          "tour begin",
        "adjust nobody draw 1", "show message 'welcome'", "goto cartesian 0 0 5 /object part /u +3", "tour end",
    }) |line| try bench.typeLine(line);
    try player.advance(1);
    try testing.checkAllAllocationFailures(testing.allocator, takeAndDrop, .{player});
    var snapshot: Snapshot = try .take(testing.allocator, player);
    defer snapshot.deinit(testing.allocator);
    const stage = &player.stage;
    const part = stage.find("part").?;
    const place = stage.bodies.items[part].values.get(.position);
    const messages = player.messages.items.len;
    // The player goes on in its own memory.
    try bench.typeLine("reset");
    try bench.typeLine("adjust group membership none");
    try bench.typeLine("body mars trail off");
    try bench.typeLine("show message 'later'");
    try player.advance(9);
    var spare = Snapshot.blank();
    try snapshot.restore(player, &spare);
    try testing.expectEqual(1, player.time);
    try testing.expectEqual(place, stage.bodies.items[part].values.get(.position));
    try testing.expectEqualSlices(u32, &.{part}, stage.bodies.items[stage.find("group").?].members.items);
    try testing.expect(stage.bodies.items[stage.find("mars").?].trail != null);
    try testing.expectEqual(messages, player.messages.items.len);
    try testing.expectEqual(1, stage.tours.items.len);
    // Only what came later can be undone.
    player.messages.items.len -= 1;
    try testing.expectError(error.MessagesGone, snapshot.restore(player, &spare));
}

test "snapshot: a copy of the stage alone goes on as the stage does" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    for ([_][]const u8{
        "declare global group",                        "declare global part",            "adjust group membership add part", "tour begin",
        "goto cartesian 1 2 3 /until +4",              "goto cartesian 0 0 5 /until +6", "tour end",                         "set blink 2 1 0.5 0",
        "goto cartesian 3 0 0 /object part /until +5",
    }) |line| try bench.typeLine(line);
    try player.advance(1);
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var copy = Snapshot.blankStage();
    copy.arena = arena.allocator();
    const stage = &player.stage;
    try Snapshot.copyStage(arena.allocator(), &copy, stage);
    try testing.expectEqual(null, copy.record);
    try testing.expectEqual(stage.now, copy.now);
    try testing.expect(copy.tours.items.ptr != stage.tours.items.ptr);
    const part = stage.find("part").?;
    // Both go on alike, each in its own memory.
    try player.advance(3);
    copy.advance(3);
    try testing.expect(stage.bodies.items[Stage.observer].values.get(.position)[0] != 0);
    for ([_]u32{ Stage.observer, part }) |body| {
        try testing.expectEqual(stage.bodies.items[body].values.get(.position), copy.bodies.items[body].values.get(.position));
    }
    try testing.expectEqualSlices(u32, &.{part}, copy.bodies.items[copy.find("group").?].members.items);
    // A second copy into the same stage uses its memory again.
    try Snapshot.copyStage(arena.allocator(), &copy, stage);
    try testing.expectEqual(1, copy.tours.items.len);
}
