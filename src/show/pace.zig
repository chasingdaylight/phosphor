//! Relates show time to operator time: the same speed, except for pauses and
//! stretches that are run fast.
const std = @import("std");
const Player = @import("Player.zig");
const apply = @import("apply.zig").apply;

/// The show runs fast until this stage time; `hold` stops it there.
pub const Rush = struct { goal: f64, hold: bool };

/// Milliseconds; shorter times between pictures count as this.
const least_update = 1;
/// Seconds within which commands of different files are due together: sums of
/// the same times differ by rounding. A guess, below any step in a show file.
const same_time = 1e-3;

/// Runs everything due up to operator time `to`.
pub fn advance(player: *Player, to: f64) error{OutOfMemory}!void {
    while (player.time < to or !player.paused) {
        if (player.paused) {
            const left = to - player.time;
            const nap = player.nap orelse left;
            if (player.nap == null or nap > left) {
                if (player.nap) |*it| it.* -= left;
                player.stage.advanceRoom(left);
                player.time = to;
                return;
            }
            player.stage.advanceRoom(nap);
            player.time += nap;
            pauseOver(player);
        }
        const from = player.stage.now;
        const turns = player.turns;
        const speed = speedOf(player);
        const span = to - player.time;
        const goal = if (player.rush) |rush| @min(from + span * speed, rush.goal) else from + span;
        try runTo(player, goal, speed);
        if (turns != player.turns) {
            player.time += (player.stage.now - from) / speed;
            continue;
        }
        const rush = player.rush orelse {
            player.time = to;
            return;
        };
        if (goal < rush.goal) {
            player.time = to;
            return;
        }
        player.time += (goal - from) / speed;
        player.rush = null;
        if (rush.hold) player.pauseFor(null);
    }
}

/// Speed of show time relative to operator time while not paused.
pub fn speedOf(player: *const Player) f64 {
    if (player.rush == null) return 1;
    return @max(1, player.most_advance * updateRate(player));
}

/// Pictures of the show per second, by `set update`.
pub fn updateRate(player: *const Player) f64 {
    return std.time.ms_per_s / @max(player.update, least_update);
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
    const nap = player.nap;
    player.paused = false;
    player.nap = null;
    try advance(player, to);
    player.paused = true;
    player.nap = nap;
}

pub fn runFast(player: *Player, goal: f64, hold: bool) void {
    player.rush = .{ .goal = goal, .hold = hold };
    player.turns += 1;
}

/// Null pauses until the operator goes on; does nothing without an operator.
pub fn pauseFor(player: *Player, seconds: ?f64) void {
    if (seconds == null and !player.holds) return;
    player.paused = true;
    player.nap = seconds;
    player.turns += 1;
}

/// The operator goes on: ends pauses, fast runs, and waiting.
pub fn goOn(player: *Player) void {
    pauseOver(player);
    player.rush = null;
    for (player.runners.items) |*runner| runner.release(player.stage.now);
}

fn pauseOver(player: *Player) void {
    player.paused = false;
    player.nap = null;
    player.turns += 1;
}

/// Advances the stage. The lens cover and the lights are things in the
/// theater: they follow operator time, however fast the show runs or if it is paused.
fn goAlong(player: *Player, to: f64, speed: f64) void {
    player.stage.advanceRoom(@max(0, to - player.stage.now) / speed);
    player.stage.advance(to);
}

/// Runs what is due up to a stage time, or until the pace changes.
fn runTo(player: *Player, to: f64, speed: f64) error{OutOfMemory}!void {
    const turns = player.turns;
    while (true) {
        var first: ?f64 = null;
        for (player.runners.items) |*runner| {
            const time = runner.due() orelse continue;
            if (time <= first orelse to) first = time;
        }
        const time = first orelse break;
        // Of the files due together, the one that began first.
        const index = for (player.runners.items, 0..) |*runner, index| {
            if ((runner.due() orelse continue) <= time + same_time) break index;
        } else unreachable;
        goAlong(player, time, speed);
        const runner = &player.runners.items[index];
        const cue = runner.script.cues[runner.next];
        runner.next += 1;
        try apply(player, index, cue);
        try player.hear();
        if (player.turns != turns) return;
    }
    goAlong(player, to, speed);
    try clearUp(player);
}

/// Removes the own objects of ended show files. That they stay until the last
/// change of the file is complete is a guess: many files end before that.
fn clearUp(player: *Player) error{OutOfMemory}!void {
    for (player.runners.items[Player.live + 1 ..], Player.live + 1..) |*runner, index| {
        if (runner.cleared or !runner.done() or runner.settled > player.stage.now) continue;
        runner.cleared = true;
        try player.stage.change(.{ .remove_owned = @intCast(index) });
    }
}
