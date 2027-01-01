//! Makes up for time in which the program stood still, as while the computer
//! slept: runs the show fast, a little with every frame, so that its picture
//! can be watched on the way to the present.
const std = @import("std");
const App = @import("App.zig");
const timing = @import("../constants/frames.zig");

const CatchUp = @This();

/// Seconds made up so far, and those left.
caught_up: f64 = 0,
remaining: f64 = 0,

pub fn isRunning(it: *const CatchUp) bool {
    return it.remaining > 0;
}

/// The part made up: 0 where the show stood still, and 1 in the present.
pub fn progress(it: *const CatchUp) f64 {
    return if (it.isRunning()) it.caught_up / (it.caught_up + it.remaining) else 1;
}

/// Lets `seconds` pass for the show, or a part of them if there are many. A
/// pause of the show stops this too, and what is left waits.
pub fn advance(app: *App, seconds: f64) error{OutOfMemory}!void {
    const it = &app.catch_up;
    if (app.player.waitsForOperator() or (!it.isRunning() and seconds <= timing.longest_step)) return app.advance(seconds);
    it.remaining += seconds;
    const idle = app.idle;
    const start = std.Io.Clock.awake.now(app.io);
    while (it.isRunning() and !app.player.waitsForOperator()) {
        const step = @min(it.remaining, timing.catch_up_step);
        try app.advance(step);
        it.caught_up += step;
        it.remaining -= step;
        if (start.durationTo(std.Io.Clock.awake.now(app.io)).toNanoseconds() > timing.catch_up_work) break;
    }
    app.idle = idle + seconds;
    if (!it.isRunning()) it.* = .{};
}

/// Hours, minutes, and seconds.
fn writeTime(out: *std.Io.Writer, seconds: f64) std.Io.Writer.Error!void {
    const total_seconds: u64 = @intFromFloat(@max(seconds, 0));
    try out.print("{d}:{d:0>2}:{d:0>2}", .{ total_seconds / 3600, total_seconds / 60 % 60, total_seconds % 60 });
}

pub fn write(it: *const CatchUp, out: *std.Io.Writer) std.Io.Writer.Error!void {
    try out.writeAll("Fast forward to the present: ");
    try writeTime(out, it.caught_up);
    try out.writeAll(" of ");
    try writeTime(out, it.caught_up + it.remaining);
    try out.print(", {d:.0} %", .{@floor(100 * it.progress())});
}
