//! Makes up for time in which the program stood still, as while the computer
//! slept: runs the show fast, a little with every frame, so that its picture
//! can be watched on the way to the present.
const std = @import("std");
const App = @import("App.zig");
const timing = @import("../constants/frames.zig");

const CatchUp = @This();

/// Seconds made up so far, and those left.
done: f64 = 0,
left: f64 = 0,

pub fn runs(it: *const CatchUp) bool {
    return it.left > 0;
}

/// The part made up: 0 where the show stood still, and 1 in the present.
pub fn share(it: *const CatchUp) f64 {
    return if (it.runs()) it.done / (it.done + it.left) else 1;
}

/// Lets `seconds` pass for the show, or a part of them if there are many. A
/// pause of the show stops this too, and what is left waits.
pub fn pass(app: *App, seconds: f64) error{OutOfMemory}!void {
    const it = &app.catch_up;
    if (app.player.waitsForOperator() or (!it.runs() and seconds <= timing.longest_step)) return app.advance(seconds);
    it.left += seconds;
    const idle = app.idle;
    const begun = std.Io.Clock.awake.now(app.io);
    while (it.runs() and !app.player.waitsForOperator()) {
        const step = @min(it.left, timing.catch_up_step);
        try app.advance(step);
        it.done += step;
        it.left -= step;
        if (begun.durationTo(std.Io.Clock.awake.now(app.io)).toNanoseconds() > timing.catch_up_work) break;
    }
    app.idle = idle + seconds;
    if (!it.runs()) it.* = .{};
}

/// Hours, minutes, and seconds.
fn writeTime(out: *std.Io.Writer, seconds: f64) std.Io.Writer.Error!void {
    const whole: u64 = @intFromFloat(@max(seconds, 0));
    try out.print("{d}:{d:0>2}:{d:0>2}", .{ whole / 3600, whole / 60 % 60, whole % 60 });
}

pub fn write(it: *const CatchUp, out: *std.Io.Writer) std.Io.Writer.Error!void {
    try out.writeAll("Fast forward to the present: ");
    try writeTime(out, it.done);
    try out.writeAll(" of ");
    try writeTime(out, it.done + it.left);
    try out.print(", {d:.0} %", .{@floor(100 * it.share())});
}
