//! A show file that is playing. Each has its own clock.
const Library = @import("Library.zig");
const Script = @import("Script.zig");

const Runner = @This();

name: []const u8 = "",
script: Script,
/// Stage time at which the file's clock read 0.
start: f64,
/// File seconds per stage second.
rate: f64,
next: usize = 0,
where: Library.Where,
/// The tour that it is telling of, by the number that the stage gave it; 0 if
/// none.
touring: u32 = 0,
/// Not a file, but one of the Digistar's own that Phosphor has built in.
system: bool = false,
/// It has the `main` command.
main: bool = false,
/// Stage time until which it waits for a time code.
held: ?f64 = null,
/// Stage time at which the last change it began is complete.
settled: f64 = 0,
/// Its own objects are gone.
cleared: bool = false,

pub fn done(runner: Runner) bool {
    return runner.next >= runner.script.cues.len;
}

pub fn finish(runner: *Runner) void {
    runner.next = runner.script.cues.len;
    runner.held = null;
}

pub fn stageTime(runner: Runner, time: f64) f64 {
    return runner.start + time / runner.rate;
}

/// Lets what comes next come `seconds` of the stage later.
pub fn hold(runner: *Runner, now: f64, seconds: f64) void {
    runner.start += seconds;
    runner.held = now + seconds;
}

/// Ends the waiting early.
pub fn release(runner: *Runner, now: f64) void {
    const held = runner.held orelse return;
    if (held > now) runner.start -= held - now;
    runner.held = null;
}
