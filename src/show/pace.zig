//! How the time of the show goes along with the operator's: at the same
//! speed, but for pauses and for a stretch that is run fast.
const std = @import("std");
const Player = @import("Player.zig");
const apply = @import("apply.zig").apply;

/// The show runs fast until this stage time, and stops there with
/// `hold`.
pub const Rush = struct { goal: f64, hold: bool };

/// Milliseconds; a shorter time between pictures counts as this.
const least_update = 1;

/// Runs everything due up to the operator's time `to`.
pub fn advance(player: *Player, to: f64) error{OutOfMemory}!void {
    while (player.time < to or !player.paused) {
        if (player.paused) {
            const left = to - player.time;
            const nap = player.nap orelse left;
            if (player.nap == null or nap > left) {
                if (player.nap) |*it| it.* -= left;
                player.stage.cover.advance(left);
                player.time = to;
                return;
            }
            player.stage.cover.advance(nap);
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

fn speedOf(player: *const Player) f64 {
    if (player.rush == null) return 1;
    return @max(1, player.most_advance * std.time.ms_per_s / @max(player.update, least_update));
}

pub fn runFast(player: *Player, goal: f64, hold: bool) void {
    player.rush = .{ .goal = goal, .hold = hold };
    player.turns += 1;
}

/// Null is until the operator goes on, and nothing if there is none.
pub fn pauseFor(player: *Player, seconds: ?f64) void {
    if (seconds == null and !player.holds) return;
    player.paused = true;
    player.nap = seconds;
    player.turns += 1;
}

/// The operator goes on: ends pauses, fast runs and waiting.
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

/// Lets the stage go on. The lens cover is a thing in the theater: it takes
/// the operator's time, however fast the show runs or if it is paused.
fn goAlong(player: *Player, to: f64, speed: f64) void {
    player.stage.cover.advance(@max(0, to - player.stage.now) / speed);
    player.stage.advance(to);
}

/// Runs what is due up to a stage time, or until the pace changes.
fn runTo(player: *Player, to: f64, speed: f64) error{OutOfMemory}!void {
    const turns = player.turns;
    while (true) {
        var best: ?usize = null;
        var best_time = to;
        for (player.runners.items, 0..) |runner, index| {
            if (runner.done()) continue;
            const time = runner.stageTime(runner.script.cues[runner.next].time);
            if (time < best_time or (best == null and time <= best_time)) {
                best = index;
                best_time = time;
            }
        }
        const index = best orelse break;
        goAlong(player, best_time, speed);
        const runner = &player.runners.items[index];
        const cue = runner.script.cues[runner.next];
        runner.next += 1;
        try apply(player, index, cue);
        try player.hear();
        if (player.turns != turns) return;
    }
    goAlong(player, to, speed);
    clearUp(player);
}

/// A show file's own objects go when it has ended. That they wait for
/// the last change it began is a guess: many files end before that.
fn clearUp(player: *Player) void {
    for (player.runners.items[Player.live + 1 ..], Player.live + 1..) |*runner, index| {
        if (runner.cleared or !runner.done() or runner.settled > player.stage.now) continue;
        runner.cleared = true;
        player.stage.removeOwned(@intCast(index));
    }
}
