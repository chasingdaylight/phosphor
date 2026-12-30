const std = @import("std");
const travel_seconds = @import("lens_cover").travel_seconds;
const Bench = @import("Bench.zig");
const Player = @import("../Player.zig");

const testing = std.testing;

test "advance: the show runs fast up to a time" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("set update 100");
    try bench.typeLine("set advance 1");
    // Ten times as fast, then stop there.
    try bench.typeLine("advance 1:00 /pause");
    try bench.player.advance(3);
    try testing.expectApproxEqAbs(30, bench.player.stage.now, 1e-9);
    try bench.player.advance(7);
    try testing.expectApproxEqAbs(60, bench.player.stage.now, 1e-9);
    try testing.expect(bench.player.paused);
    try bench.typeLine("continue");
    try bench.player.advance(8);
    try testing.expectApproxEqAbs(61, bench.player.stage.now, 1e-9);
    try testing.expectEqual(8, bench.player.time);
}

test "set showtime: by the clock of the file" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.player.advance(10);
    try bench.show("fast",
        \\0:00 declare global a
        \\ set showtime 1:40
        \\1:40 adjust a brightness 30
        \\1:41 set showtime 1:00
        \\1:42 end
    );
    // 50 times as fast.
    try bench.player.advance(12.5);
    try testing.expectEqual(30, bench.get("a", .brightness)[0]);
    try testing.expectApproxEqAbs(110.5, bench.player.stage.now, 1e-6);
    try bench.player.advance(13.5);
    try testing.expectEqualStrings("the show time is past 1:00.00 already", bench.player.messages.items[0].text);
    try testing.expectApproxEqAbs(111.5, bench.player.stage.now, 1e-6);
}

test "pause: until the operator goes on, or for a time" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("pause 2");
    try bench.player.advance(1.5);
    try testing.expectEqual(0, bench.player.stage.now);
    try bench.player.advance(3);
    try testing.expectApproxEqAbs(1, bench.player.stage.now, 1e-9);
    try bench.typeLine("pause");
    try bench.player.advance(100);
    try testing.expectApproxEqAbs(1, bench.player.stage.now, 1e-9);
    try bench.typeLine("continue");
    try bench.player.advance(101);
    try testing.expectApproxEqAbs(2, bench.player.stage.now, 1e-9);
    // Without an operator, nobody could go on.
    bench.player.holds = false;
    try bench.typeLine("pause");
    try testing.expect(!bench.player.paused);
}

test "play: a file that ends as another begins comes first" {
    // Started at different times, their sums round to either side.
    for (0..40) |i| {
        var bench: Bench = undefined;
        try bench.init();
        defer bench.deinit();
        const start = 0.1 + 0.3 * @as(f64, @floatFromInt(i));
        try bench.player.advance(start);
        try bench.show("one",
            \\+0.1 declare global a
            \\+18.4 adjust a brightness 10
            \\+0.1 adjust a brightness 10
            \\ end
        );
        try bench.show("two", "0:18.6 adjust a brightness 20\n0:18.7 end");
        try bench.player.advance(start + 18.65);
        try testing.expectEqual(20, bench.get("a", .brightness)[0]);
    }
}

test "synchronize: a file waits for its time code" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.expectReply("show synchronize", "no time code yet, follow");
    try bench.show("sync",
        \\0:00 declare global a
        \\ synchronize 10:00 /wait
        \\0:01 synchronize 10:05 /wait
        \\ adjust a brightness 10
        \\0:02 synchronize 10:03 /wait
        \\ adjust a brightness 20
        \\0:03 synchronize 1:00:00 /wait
        \\ adjust a brightness 30
        \\0:04 end
    );
    try bench.show("other", "0:02 declare global b\n0:09 end");
    try bench.player.advance(4.9);
    try testing.expectEqual(100, bench.get("a", .brightness)[0]);
    // The others go on.
    _ = bench.get("b", .brightness);
    try testing.expectEqualStrings("sync waits 4.0 s for time code 10:05.00", bench.player.messages.items[1].text);
    try bench.expectReply("show synchronize", "time code 10:04.90, follow");
    try bench.player.advance(5.1);
    try testing.expectEqual(10, bench.get("a", .brightness)[0]);
    // That code is past.
    try bench.player.advance(6.1);
    try testing.expectEqual(20, bench.get("a", .brightness)[0]);
    try bench.player.advance(100);
    try testing.expectEqual(20, bench.get("a", .brightness)[0]);
    try bench.typeLine("continue");
    try bench.player.advance(100.1);
    try testing.expectEqual(30, bench.get("a", .brightness)[0]);
    // The file goes on from there by its own clock.
    try testing.expectEqual(1, bench.player.playingCount());
    try bench.player.advance(101.1);
    try testing.expectEqual(0, bench.player.playingCount());
    try bench.typeLine("synchronize ignore");
    try bench.show("free", "0:00 synchronize 30:00 /wait\n0:01 adjust a brightness 40\n");
    try bench.player.advance(103);
    try testing.expectEqual(40, bench.get("a", .brightness)[0]);
}

test "main: another main file ends the first" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.show("one", "0:00 main\n9:00 end\n");
    try bench.player.advance(1);
    try bench.show("two", "0:00 main\n9:00 end\n");
    try bench.player.advance(2);
    try testing.expectEqual(1, bench.player.playingCount());
    try testing.expectEqualStrings("one ended: another main file has begun", bench.player.messages.items[0].text);
}

test "projector: the cover travels on while the show is paused or runs fast" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("projector lenscover close");
    try bench.player.advance(1);
    bench.player.pauseFor(null);
    const now = stage.now;
    try bench.player.advance(3);
    try testing.expectApproxEqAbs(1 - 3.0 / travel_seconds, stage.cover.opening, 1e-9);
    try testing.expectEqual(now, stage.now);
    // A command during the pause turns it back.
    try bench.typeLine("projector lenscover open");
    try bench.player.advance(4);
    try testing.expect(bench.player.paused);
    try testing.expectApproxEqAbs(1 - 2.0 / travel_seconds, stage.cover.opening, 1e-9);
    bench.player.resumeShow();
    try bench.typeLine("projector lenscover close");
    bench.player.runFast(stage.now + 1000, true);
    try bench.player.advance(5);
    try testing.expect(stage.now > now + 10);
    try testing.expectApproxEqAbs(1 - 3.0 / travel_seconds, stage.cover.opening, 1e-6);
}

test "projector: the cover travels, and only the beam is the light" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try testing.expectEqual(1, stage.cover.opening);
    try bench.typeLine("projector lenscover close");
    try bench.player.advance(travel_seconds / 2.0);
    try testing.expectApproxEqAbs(0.5, stage.cover.opening, 1e-9);
    try bench.typeLine("proj lens open");
    try bench.player.advance(travel_seconds);
    try testing.expectApproxEqAbs(1, stage.cover.opening, 1e-9);
    try testing.expectEqual(1, stage.light());
    try bench.typeLine("projector beam off");
    try testing.expectEqual(0, stage.light());
    // A reset moves neither.
    try bench.typeLine("proj lens close");
    try bench.typeLine("reset");
    try bench.player.advance(20);
    try testing.expectEqual(0, stage.cover.opening);
    try testing.expectEqual(0, stage.light());
    try bench.typeLine("projector beam on");
    try testing.expectEqual(1, stage.light());
}

test "stepPaused: a paused show goes on by one picture and stays paused" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    try bench.typeLine("set update 25");
    try bench.show("steps",
        \\0:00 declare global a
        \\ adjust a brightness 0
        \\ adjust a brightness 60 /until +1
        \\0:02 continue
        \\0:03 pause 5
        \\0:09 end
    );
    try player.advance(0.5);
    // Not paused: nothing to do.
    try player.stepPaused(1);
    try testing.expectEqual(0.5, player.stage.now);
    try bench.typeLine("pause");
    try player.advance(4);
    try testing.expectEqual(0.5, player.stage.now);
    const picture = player.pictureSeconds();
    try testing.expectEqual(0.025, picture);
    try player.stepPaused(picture);
    try testing.expect(player.waitsForOperator());
    try testing.expectApproxEqAbs(0.5 + picture, player.stage.now, 1e-12);
    try testing.expectApproxEqAbs(60 * (0.5 + picture), bench.get("a", .brightness)[0], 1e-9);
    try testing.expectApproxEqAbs(4 + picture, player.time, 1e-12);
    // The commands of the show do not end the pause of the operator.
    try player.stepPaused(3);
    try testing.expect(player.waitsForOperator());
    try testing.expectApproxEqAbs(3, player.stage.now, 1e-9);
    try player.advance(20);
    try testing.expectApproxEqAbs(3, player.stage.now, 1e-9);
    // A pause for a time is kept through a step.
    try bench.typeLine("pause 2");
    try player.stepPaused(picture);
    try testing.expectEqual(2, player.pause_left.?);
    try testing.expectApproxEqAbs(3 + picture, player.stage.now, 1e-9);
}
