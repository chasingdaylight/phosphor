//! The jog wheel: it steps a paused show, one second of pictures per turn,
//! and does nothing while the show runs.
const std = @import("std");
const Run = @import("replaying.zig").Run;

const testing = std.testing;

const rate = 50.0;

test "history: the jog wheel steps the paused show" {
    var run: Run = undefined;
    try run.init(null, true);
    defer run.deinit();
    const history = run.history.?;
    const player = &run.bench.player;
    try run.submit(.{ .pictures_per_second = rate });
    try run.submit(.{ .command = "declare global ship" });
    try run.submit(.{ .command = "adjust ship brightness 0" });
    try run.submit(.{ .command = "adjust ship brightness 90 /until +9" });
    for (0..150) |_| try history.advance(player.time + 1.0 / rate);
    const entries = history.journal.entries.items.len;

    // While the show runs, a turn does nothing.
    try testing.expect(!try history.turnWheel(0.5));
    try testing.expect(!try history.turnWheel(-0.5));
    try testing.expectEqual(0, history.picturesBehind());
    try run.holdShow();
    try testing.expect(!try history.turnWheel(0.004));
    try testing.expectEqual(0, history.picturesBehind());

    // A turn of 1/50 is one picture, and back again is the same moment.
    const time = player.time;
    const now = player.stage.now;
    const pictures = history.journal.times.items.len;
    try testing.expect(try history.turnWheel(1.0 / rate));
    try testing.expectEqual(pictures + 1, history.journal.times.items.len);
    try testing.expectApproxEqAbs(time + 1.0 / rate, player.time, 1e-12);
    try testing.expect(try history.turnWheel(-1.0 / rate));
    try testing.expectEqual(1, history.picturesBehind());
    try testing.expectEqual(time, player.time);
    try testing.expectEqual(now, player.stage.now);
    try testing.expectApproxEqAbs(30, brightness(run), 1e-6);

    // Parts of a picture add up.
    try testing.expect(!try history.turnWheel(-0.4 / rate));
    try testing.expect(!try history.turnWheel(-0.4 / rate));
    try testing.expectEqual(1, history.picturesBehind());
    try testing.expect(try history.turnWheel(-0.4 / rate));
    try testing.expectEqual(2, history.picturesBehind());
    try testing.expect(try history.turnWheel(-1.0 / rate));
    try testing.expectEqual(3, history.picturesBehind());

    // A full turn is one second, whole or in small parts.
    const from = player.time;
    try testing.expect(try history.turnWheel(-1));
    try testing.expectEqual(53, history.picturesBehind());
    try testing.expectApproxEqAbs(from - 1, player.time, 1e-9);
    try testing.expectApproxEqAbs(now - 0.04 - 1, player.stage.now, 1e-9);
    for (0..300) |_| _ = try history.turnWheel(1.0 / 300.0);
    try testing.expectEqual(3, history.picturesBehind());
    try testing.expectApproxEqAbs(from, player.time, 1e-9);

    // The turns were no inputs.
    try testing.expectEqual(entries + 1, history.journal.entries.items.len);
    try testing.expect(history.isSteppedBack());
}

fn brightness(run: Run) f64 {
    const stage = &run.bench.player.stage;
    return stage.bodies.items[stage.find("ship").?].values.get(.brightness)[0];
}
