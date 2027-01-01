//! Relates show time to operator time: the same speed, except for pauses and
//! stretches that are run fast.
const std = @import("std");
const Player = @import("Player.zig");
const apply = @import("apply.zig").apply;

/// The show runs fast until this stage time; `hold` stops it there.
pub const FastRun = struct { goal: f64, hold: bool };

/// Milliseconds; shorter times between pictures count as this.
const min_update = 1;
/// Seconds within which commands of different files are due together: sums of
/// the same times differ by rounding. A guess, below any step in a show file.
const due_tolerance = 1e-3;

/// Runs everything due up to operator time `to`.
pub fn advance(player: *Player, to: f64) error{OutOfMemory}!void {
    while (player.time < to or !player.paused) {
        if (player.paused) {
            const left = to - player.time;
            const pause_left = player.pause_left orelse left;
            if (player.pause_left == null or pause_left > left) {
                if (player.pause_left) |*it| it.* -= left;
                player.stage.advanceRoom(left);
                player.time = to;
                return;
            }
            player.stage.advanceRoom(pause_left);
            player.time += pause_left;
            endPause(player);
        }
        const from = player.stage.now;
        const pace_changes = player.pace_changes;
        const speed = speedOf(player);
        const span = to - player.time;
        const goal = if (player.fast_run) |fast_run| @min(from + span * speed, fast_run.goal) else from + span;
        try runTo(player, goal, speed);
        if (pace_changes != player.pace_changes) {
            player.time += (player.stage.now - from) / speed;
            continue;
        }
        const fast_run = player.fast_run orelse {
            player.time = to;
            return;
        };
        if (goal < fast_run.goal) {
            player.time = to;
            return;
        }
        player.time += (goal - from) / speed;
        player.fast_run = null;
        if (fast_run.hold) player.pauseFor(null);
    }
}

/// Speed of show time relative to operator time while not paused.
pub fn speedOf(player: *const Player) f64 {
    if (player.fast_run == null) return 1;
    return @max(1, player.max_advance * updateRate(player));
}

/// Pictures of the show per second, by `set update`.
pub fn updateRate(player: *const Player) f64 {
    return std.time.ms_per_s / @max(player.update, min_update);
}

/// Seconds between two pictures of the show.
pub fn pictureSeconds(player: *const Player) f64 {
    return 1 / updateRate(player);
}

/// Lets a paused show run on for `seconds` of operator time, and leaves it
/// paused as it was, whatever its commands say. Does nothing if it is not
/// paused.
pub fn stepPaused(player: *Player, seconds: f64) error{OutOfMemory}!void {
    return stepPausedTo(player, player.time + seconds);
}

/// The same, up to operator time `to`.
pub fn stepPausedTo(player: *Player, to: f64) error{OutOfMemory}!void {
    if (!player.paused) return;
    const pause_left = player.pause_left;
    player.paused = false;
    player.pause_left = null;
    try advance(player, to);
    player.paused = true;
    player.pause_left = pause_left;
}

pub fn runFast(player: *Player, goal: f64, hold: bool) void {
    player.fast_run = .{ .goal = goal, .hold = hold };
    player.pace_changes += 1;
}

/// Null pauses until the operator goes on; does nothing without an operator.
pub fn pauseFor(player: *Player, seconds: ?f64) void {
    if (seconds == null and !player.holds) return;
    player.paused = true;
    player.pause_left = seconds;
    player.pace_changes += 1;
}

/// The operator goes on: ends pauses, fast runs, and waiting.
pub fn resumeShow(player: *Player) void {
    endPause(player);
    player.fast_run = null;
    for (player.runners.items) |*runner| runner.endWait(player.stage.now);
}

fn endPause(player: *Player) void {
    player.paused = false;
    player.pause_left = null;
    player.pace_changes += 1;
}

/// Advances the stage. The lens cover and the lights are things in the
/// theater: they follow operator time, however fast the show runs or if it is paused.
fn advanceStage(player: *Player, to: f64, speed: f64) void {
    player.stage.advanceRoom(@max(0, to - player.stage.now) / speed);
    player.stage.advance(to);
}

/// Runs what is due up to a stage time, or until the pace changes.
fn runTo(player: *Player, to: f64, speed: f64) error{OutOfMemory}!void {
    const pace_changes = player.pace_changes;
    while (true) {
        var first: ?f64 = null;
        for (player.runners.items) |*runner| {
            const time = runner.nextCueTime() orelse continue;
            if (time <= first orelse to) first = time;
        }
        const time = first orelse break;
        // Of the files due together, the one that began first.
        const index = for (player.runners.items, 0..) |*runner, index| {
            if ((runner.nextCueTime() orelse continue) <= time + due_tolerance) break index;
        } else unreachable;
        advanceStage(player, time, speed);
        const runner = &player.runners.items[index];
        const cue = runner.script.cues[runner.next];
        runner.next += 1;
        try apply(player, index, cue);
        try player.forwardRemarks();
        if (player.pace_changes != pace_changes) return;
    }
    advanceStage(player, to, speed);
    try removeEndedObjects(player);
}

/// Removes the own objects of ended show files. That they stay until the last
/// change of the file is complete is a guess: many files end before that.
fn removeEndedObjects(player: *Player) error{OutOfMemory}!void {
    for (player.runners.items[Player.live + 1 ..], Player.live + 1..) |*runner, index| {
        if (runner.cleared or !runner.done() or runner.last_change_end > player.stage.now) continue;
        runner.cleared = true;
        try player.stage.change(.{ .remove_owned = @intCast(index) });
    }
}
