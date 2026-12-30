const std = @import("std");
const expect_same = @import("expect_same.zig");
const History = @import("../History.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");
const replaying = @import("replaying.zig");

const testing = std.testing;
const expectSteps = replaying.expectSteps;
const picture = replaying.picture;
const Run = replaying.Run;

test "history: gradual changes, with commands typed before and during the show" {
    try expectSteps(.{ .steps = &.{
        .{ .enter = "declare global ship" },
        .{ .enter = "draw stellar ship" },
        .{ .enter = "adjust ship brightness 20" },
        .{ .enter = "date now" },
        .{ .show = .{ .name = "gradual", .text =
        \\0:00 goto cartesian 1 2 3 /object ship /until +6
        \\ adjust ship brightness 90 /until +8
        \\ attitude relative 90 0 0 /until +5
        \\ goto relative rate 1 0 0
        \\ date rate 3
        \\0:03 goto stop /until +2
        \\ show message 'halfway'
        \\ adjust nobody brightness 5
        \\0:06 end
        } },
        .{ .pass = 2 },
        .{ .enter = "adjust ship brightness 10 /until +3" },
        .{ .enter = "no such command" },
        .{ .enter = "date today 21:30 /until +2" },
        .{ .pass = 1.5 },
        .{ .enter = "show globals" },
        .{ .pass = 3 },
    } });
}

test "history: a tour" {
    try expectSteps(.{ .steps = &.{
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
        .{ .pass = 4 },
        .{ .enter = "goto cartesian 1 1 1 /until +1" },
        .{ .pass = 2 },
    } });
}

const main_file =
    \\0:00 declare global tree
    \\ play part
    \\ play /digistar/bin/reset
    \\0:01 adjust tree brightness 30 /until +4
    \\0:02 play part
    \\ play missing
    \\0:05 end
    \\
;

const part_file =
    \\0:00 declare local leaf
    \\ draw stellar leaf
    \\ adjust leaf brightness 70 /until +3
    \\ adjust leaf definition picture nothing
    \\0:01 end
    \\
;

test "history: a file that plays another, which is changed on disk afterward" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "main.sfa", .data = main_file });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "part.sfa", .data = part_file });
    var space: [64]u8 = undefined;
    const root = try std.mem.print(&space, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    try expectSteps(.{ .root = root, .steps = &.{
        .{ .play = "main" },
        .{ .pass = 3 },
        .{ .enter = "stop" },
        .{ .pass = 1 },
    } });

    var run: Run = undefined;
    try run.init(root, true);
    defer run.deinit();
    try run.play(&.{ .{ .pass = 1 }, .{ .play = "main" }, .{ .pass = 3 } });
    try run.holdShow();
    const history = run.history.?;
    const player = &run.bench.player;
    const runners = player.runners.items.len;
    // The past plays what was read then.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "part.sfa", .data = "0:00 declare global other\n0:09 end\n" });
    try tmp.dir.deleteFile(testing.io, "main.sfa");
    for (0..100) |_| _ = try history.step(picture, false);
    try testing.expectEqual(1, player.runners.items.len);
    while (history.isSteppedBack()) _ = try history.step(1, true);
    try testing.expectEqual(runners, player.runners.items.len);
    try testing.expect(player.stage.find("other") == null);
    try testing.expect(player.stage.findOf("leaf", 4) != null);
}

test "history: buttons and dials" {
    try expectSteps(.{ .steps = &.{
        .{ .show = .{ .name = "box", .text =
        \\0:00 declare global ship
        \\ buttons 1 2 object ship
        \\ buttons 1 3 body mars trail
        \\ buttons 1 4 pause
        \\ buttons 1 6 body mars orrery
        \\ buttons 2 1 level 1
        \\ dials 1 attitude inertial /object ship
        \\0:02 adjust ship brightness 30 /until +5
        \\0:08 end
        } },
        .{ .pass = 1 },
        .{ .press = 2 },
        .{ .press = 3 },
        .{ .press = 6 },
        .{ .dial = .{ .index = 0, .turns = 0.1 } },
        .{ .dial = .{ .index = 5, .turns = -0.3 } },
        .{ .room = .cove },
        .{ .room = .strobe },
        .{ .pass = 1 },
        .{ .press = 4 },
        .{ .pass = 0.5 },
        .step,
        .step,
        .{ .press = 16 },
        .{ .press = 4 },
        .{ .pass = 2 },
        .{ .enter = "projector lenscover close" },
        .{ .pass = 0.5 },
    } });
}

test "history: trails, a date that steps, and steps of the paused show at the end" {
    try expectSteps(.{ .steps = &.{
        .{ .enter = "date 2451545" },
        .{ .enter = "goto object earth" },
        .{ .enter = "body mars trail on" },
        .{ .enter = "body jupiter trail on" },
        .{ .enter = "date step 2 days /clock 0.25" },
        .{ .pass = 3 },
        .{ .enter = "body jupiter trail off" },
        .{ .enter = "body saturn trail on" },
        .{ .enter = "date rate 20" },
        .{ .pass = 2 },
        .{ .enter = "pause" },
        .step,
        .step,
        .step,
    } });
}

fn atAnchor(history: *History) !void {
    try testing.expectEqual(1, history.marks.items.len);
    try testing.expectEqual(History.Why.reset, history.why);
    try testing.expectEqual(0, history.journal.times.items.len);
}

test "history: a reset is as far back as it goes" {
    try expectSteps(.{ .steps = &.{
        .{ .enter = "declare global ship" },
        .{ .enter = "draw stellar ship" },
        .{ .enter = "goto cartesian 1 0 0 /object ship /until +9" },
        .{ .pass = 3 },
        .{ .enter = "save ship" },
        .{ .enter = "reset" },
        .{ .enter = "adjust ship brightness 70 /until +4" },
        .{ .pass = 2.5 },
    } });

    var run: Run = undefined;
    try run.init(null, true);
    defer run.deinit();
    const history = run.history.?;
    try run.play(&.{ .{ .pass = 5 }, .{ .enter = "reset" } });
    try atAnchor(history);
    try run.play(&.{ .{ .pass = 1 }, .{ .play = "/digistar/bin/reset" }, .{ .pass = 1 } });
    try testing.expect(history.journal.times.items.len >= 60);
    try run.submit(.{ .system = .stop });
    try atAnchor(history);
    try run.play(&.{ .{ .show = .{ .name = "resets", .text = "0:01 reset\n0:02 end" } }, .{ .pass = 1.5 } });
    try testing.expectEqual(History.Why.reset, history.why);
    try testing.expect(history.journal.times.items.len < 20);
    try history.startOver(.taken_over);
    try testing.expectEqual(0, history.journal.end().entries);
    try testing.expectEqual(History.Why.taken_over, history.why);
}

test "history: an input while stepped back discards what came after" {
    var run: Run = undefined;
    try run.init(null, true);
    defer run.deinit();
    const history = run.history.?;
    const player = &run.bench.player;
    try run.play(&.{
        .{ .enter = "declare global ship" },
        .{ .enter = "adjust ship brightness 0" },
        .{ .enter = "adjust ship brightness 90 /until +9" },
        .{ .pass = 4 },
        .{ .enter = "show message 'later'" },
        .{ .pass = 2 },
    });
    try testing.expectEqual(.not_paused, try history.step(picture, false));
    try run.holdShow();
    const messages = player.messages.items.len;
    for (0..90) |_| try testing.expectEqual(.moved, try history.step(picture, false));
    try testing.expectEqual(90, history.place.pictures);
    try testing.expectEqual(messages - 1, player.messages.items.len);
    try testing.expect(history.isSteppedBack() and player.waitsForOperator());
    // Time stands still there.
    try history.advance(player.time + 1);
    try testing.expectApproxEqAbs(3, player.time, 1e-9);
    try run.submit(.{ .command = "show message 'instead'" });
    try testing.expect(!history.isSteppedBack() and player.waitsForOperator());
    try testing.expectEqual(90, history.journal.times.items.len);
    try testing.expectEqualStrings("instead", player.messages.items[player.messages.items.len - 1].text);
    for (history.marks.items) |mark| try testing.expect(mark.place.pictures <= 90);
    // Forward is now a step of the paused show, and back again undoes it.
    try testing.expectEqual(.moved, try history.step(picture, true));
    try testing.expectEqual(91, history.journal.times.items.len);
    try testing.expectEqual(.moved, try history.step(picture, false));
    try testing.expectEqual(messages, player.messages.items.len);
    try testing.expectApproxEqAbs(30, player.stage.bodies.items[player.stage.find("ship").?].values.get(.brightness)[0], 1e-6);
    // The same as a player that was held there.
    var straight: Run = undefined;
    try straight.init(null, false);
    defer straight.deinit();
    straight.max_pictures = 90;
    try straight.play(&.{
        .{ .enter = "declare global ship" },
        .{ .enter = "adjust ship brightness 0" },
        .{ .enter = "adjust ship brightness 90 /until +9" },
        .{ .pass = 4 },
    });
    straight.stopped = false;
    try straight.submit(.stand);
    try straight.submit(.{ .command = "show message 'instead'" });
    try expect_same.players(&straight.bench.player, player);
    // Going on from there plays the show.
    try run.submit(.{ .system = .pause });
    try run.play(&.{.{ .pass = 1 }});
    try testing.expect(!player.paused);
    try testing.expectApproxEqAbs(4, player.stage.now, 1e-9);
}

test "history: old snapshots are thinned, under a limit of memory" {
    var run: Run = undefined;
    try run.init(null, true);
    defer run.deinit();
    const history = run.history.?;
    const player = &run.bench.player;
    try run.submit(.{ .command = "body mars trail on" });
    for (0..400) |_| try history.advance(player.time + 0.5);
    const marks = history.marks.items;
    try testing.expectEqual(0, marks[0].at);
    try testing.expect(marks.len > 30 and marks.len < 45);
    for (marks[1..], marks[0 .. marks.len - 1]) |mark, before| {
        const recent = player.time - before.at <= history.rules.recent;
        const old = player.time - mark.at > history.rules.recent;
        const gap = mark.at - before.at;
        if (recent) try testing.expectEqual(history.rules.spacing, gap);
        if (old) try testing.expectEqual(history.rules.old_spacing, gap);
        try testing.expect(gap >= history.rules.spacing and gap <= history.rules.old_spacing);
    }
    try testing.expectEqual(player.time, marks[marks.len - 1].at);
    // Room for about five.
    history.rules.snapshot_bytes = marks[1].bytes * 5 + marks[1].bytes / 2;
    for (0..8) |_| try history.advance(player.time + 0.5);
    try testing.expect(history.marks.items.len >= 5 and history.marks.items.len <= 6);
    try testing.expect(history.snapshotBytes() <= history.rules.snapshot_bytes);
    try testing.expectEqual(0, history.marks.items[0].at);
    // Still every moment can be reached.
    try run.holdShow();
    try testing.expectEqual(.moved, try history.step(150, false));
    try testing.expectApproxEqAbs(54, player.time, 1e-9);
    try testing.expectEqual(.moved, try history.step(1000, false));
    try testing.expectEqual(0, player.time);
    try testing.expectEqual(.at_start, try history.step(1, false));
    // No room at all: only the anchor is left.
    history.rules.snapshot_bytes = 0;
    while (history.isSteppedBack()) _ = try history.step(50, true);
    try testing.expectEqual(.moved, try history.step(3, true));
    try testing.expectEqual(1, history.marks.items.len);
}

fn dateOf(player: *const Player) f64 {
    return player.stage.bodies.items[Stage.observer].values.get(.date)[0];
}

test "history: date now gives the moment that was read" {
    var run: Run = undefined;
    try run.init(null, true);
    defer run.deinit();
    const history = run.history.?;
    const player = &run.bench.player;
    player.wall = .system;
    try run.play(&.{ .{ .pass = 1 }, .{ .enter = "date now" }, .{ .pass = 0.5 }, .{ .enter = "date today 12:00" }, .{ .pass = 0.5 } });
    try run.holdShow();
    const noon = dateOf(player);
    try testing.expectEqual(.moved, try history.step(0.75, false));
    const read = dateOf(player);
    try testing.expect(read != noon and read != Stage.default_date);
    // The clock has gone on since.
    try testing.io.sleep(.fromMilliseconds(20), .awake);
    try testing.expectEqual(.moved, try history.step(1, false));
    try testing.expectEqual(Stage.default_date, dateOf(player));
    try testing.expectEqual(.moved, try history.step(1.25, true));
    try testing.expectEqual(read, dateOf(player));
    try testing.expectEqual(.moved, try history.step(1, true));
    try testing.expectEqual(noon, dateOf(player));
    try testing.expect(!history.isSteppedBack());
}
