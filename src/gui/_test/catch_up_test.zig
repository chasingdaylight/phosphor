const std = @import("std");
const Bench = @import("Bench.zig");
const CatchUp = @import("../CatchUp.zig");
const theme = @import("../theme.zig");

const testing = std.testing;

test "catch up: a long gap is made up in parts, a short one at once" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    defer bench.deinit();
    const app = &bench.app;
    try CatchUp.advance(app, 0.5);
    try testing.expect(!app.catch_up.isRunning());
    try testing.expectApproxEqAbs(0.5, app.player.time, 1e-9);
    // Four hours.
    try CatchUp.advance(app, 14400);
    try testing.expect(app.catch_up.isRunning());
    try testing.expect(app.catch_up.progress() < 1);
    try testing.expectApproxEqAbs(14400, app.catch_up.caught_up + app.catch_up.remaining, 1e-6);
    // The blinking cursor keeps to the clock.
    try testing.expectApproxEqAbs(14400.5, app.idle, 1e-6);
    // A pause stops it, and it goes on afterward.
    app.player.pauseFor(null);
    const left = app.catch_up.remaining;
    try CatchUp.advance(app, 1);
    try testing.expectEqual(left, app.catch_up.remaining);
    app.player.resumeShow();
    app.catch_up.remaining = 0.1;
    try CatchUp.advance(app, 0.01);
    try testing.expect(!app.catch_up.isRunning());
    try testing.expectEqual(1, app.catch_up.progress());
}

test "catch up: what the status bar says" {
    var buffer: [96]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buffer);
    const half: CatchUp = .{ .caught_up = 3725, .remaining = 3725 };
    try half.write(&out);
    try testing.expectEqualStrings("Fast forward to the present: 1:02:05 of 2:04:10, 50 %", out.buffered());
}

test "catch up: the status bar fills, and is as before afterward" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    defer bench.deinit();
    const app = &bench.app;
    const bar = &app.screen.?.status;
    const at = bar.box.y + 1;
    app.catch_up = .{ .caught_up = 30, .remaining = 90 };
    _ = try app.draw();
    try testing.expectEqual(400, bar.line.filled);
    const canvas = &app.screen.?.canvas;
    const color = struct {
        fn of(it: anytype, x: usize, y: i32) u32 {
            return it.row(@intCast(y))[x] & 0xffffff;
        }
    }.of;
    try testing.expectEqual(theme.progress, color(canvas, 399, at));
    try testing.expectEqual(theme.panel, color(canvas, 400, at));
    app.catch_up = .{};
    _ = try app.draw();
    try testing.expectEqual(0, bar.line.filled);
    try testing.expectEqual(theme.panel, color(canvas, 0, at));
}
