//! Receives turns from dials outside the program, such as a dial box on a
//! serial line. Any thread may call `add`; the show thread calls `apply` for
//! each picture. Only movement counts, not position: a reader of a device
//! that reports positions must pass differences and drop the first after
//! connecting.
const std = @import("std");
const dials_constants = @import("../../constants/dials.zig");
const History = @import("../History.zig");

const Input = @This();

/// Resolution: parts per turn.
const parts_per_turn = 1 << 16;

/// Clockwise turns since the last `apply`. Sums, so that a slow picture loses
/// nothing, and no queue can overflow.
pending_turns: [dials_constants.count]std.atomic.Value(i64) = @splat(.init(0)),
/// How much one turn changes, fixed from the first movement until the dial
/// rests, so that turning back undoes it. Only for `apply`.
per_turn: [dials_constants.count]f64 = @splat(0),
idle_seconds: [dials_constants.count]f64 = @splat(std.math.inf(f64)),

/// Dial `index` (from 0, down the first column, then the second) was turned
/// by `counts`, clockwise if positive; `counts_per_turn` counts make one turn. Unknown
/// dials are ignored.
pub fn add(input: *Input, index: usize, counts: i32, counts_per_turn: u16) void {
    if (index >= dials_constants.count or counts_per_turn == 0) return;
    _ = input.pending_turns[index].fetchAdd(@divTrunc(@as(i64, counts) * parts_per_turn, counts_per_turn), .monotonic);
}

/// Turns the dials of the player by what came in; `seconds` have passed
/// since the last call. True if the picture changed. Input while the dials
/// are off is dropped.
pub fn apply(input: *Input, history: *History, seconds: f64) error{OutOfMemory}!bool {
    const dials = &history.player.devices.dials;
    var changed = false;
    for (0..dials_constants.count) |index| {
        input.idle_seconds[index] += seconds;
        const moved = input.pending_turns[index].swap(0, .monotonic);
        if (moved == 0) continue;
        if (input.idle_seconds[index] > dials_constants.idle_timeout) input.per_turn[index] = dials.perTurn(&history.player.stage, index);
        input.idle_seconds[index] = 0;
        const turns = @as(f64, @floatFromInt(moved)) / parts_per_turn;
        if (try history.turn(index, turns, input.per_turn[index])) changed = true;
    }
    return changed;
}
