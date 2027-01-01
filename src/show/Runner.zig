//! A show file that is playing. Each has its own clock.
const Library = @import("Library.zig");
const Script = @import("Script.zig");

const Runner = @This();

name: []const u8 = "",
script: Script,
/// Stage time at which the file clock read 0.
start: f64,
/// File seconds per stage second.
rate: f64,
next: usize = 0,
where: Library.Where,
/// The file that started it, as its place among the runners; null if the
/// operator did.
parent: ?u32 = null,
/// The current tour, by its number on the stage; 0 if none.
tour_number: u32 = 0,
/// Not a file, but a Digistar system show built into Phosphor.
system: bool = false,
/// It has the `main` command.
main: bool = false,
/// Stage time until which it waits for a time code.
wait_until: ?f64 = null,
/// Stage time at which the last change it began is complete.
last_change_end: f64 = 0,
/// Its own objects are gone.
cleared: bool = false,

pub fn done(runner: Runner) bool {
    return runner.next >= runner.script.cues.len;
}

pub fn finish(runner: *Runner) void {
    runner.next = runner.script.cues.len;
    runner.wait_until = null;
}

pub fn stageTime(runner: Runner, time: f64) f64 {
    return runner.start + time / runner.rate;
}

/// Stage time of its next command, if any is left.
pub fn nextCueTime(runner: *const Runner) ?f64 {
    return if (runner.done()) null else runner.stageTime(runner.script.cues[runner.next].time);
}

/// Delays what comes next by `seconds` of stage time.
pub fn delay(runner: *Runner, now: f64, seconds: f64) void {
    runner.start += seconds;
    runner.wait_until = now + seconds;
}

/// Ends the waiting early.
pub fn endWait(runner: *Runner, now: f64) void {
    const wait_until = runner.wait_until orelse return;
    if (wait_until > now) runner.start -= wait_until - now;
    runner.wait_until = null;
}
