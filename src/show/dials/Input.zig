//! Receives turns from dials outside the program, such as a dial box on a
//! serial line. Any thread may call `add`; the show thread calls `apply` for
//! each picture. Only movement counts, not position: a reader of a device
//! that reports positions must pass differences and drop the first after
//! connecting.
const std = @import("std");
const usual = @import("../../constants/dials.zig");
const History = @import("../History.zig");

const Input = @This();

/// Resolution: parts per turn.
const whole = 1 << 16;

/// Clockwise turns since the last `apply`. Sums, so that a slow picture loses
/// nothing, and no queue can overflow.
turned: [usual.count]std.atomic.Value(i64) = @splat(.init(0)),
/// How much one turn changes, fixed from the first movement until the dial
/// rests, so that turning back undoes it. Only for `apply`.
per_turn: [usual.count]f64 = @splat(0),
still: [usual.count]f64 = @splat(std.math.inf(f64)),

/// Dial `index` (from 0, down the first column, then the second) was turned
/// by `counts`, clockwise if positive; `a_turn` counts make one turn. Unknown
/// dials are ignored.
pub fn add(input: *Input, index: usize, counts: i32, a_turn: u16) void {
    if (index >= usual.count or a_turn == 0) return;
    _ = input.turned[index].fetchAdd(@divTrunc(@as(i64, counts) * whole, a_turn), .monotonic);
}

/// Turns the dials of the player by what came in; `seconds` have passed
/// since the last call. True if the picture changed. Input while the dials
/// are off is dropped.
pub fn apply(input: *Input, history: *History, seconds: f64) error{OutOfMemory}!bool {
    const dials = &history.player.devices.dials;
    var any = false;
    for (0..usual.count) |index| {
        input.still[index] += seconds;
        const moved = input.turned[index].swap(0, .monotonic);
        if (moved == 0) continue;
        if (input.still[index] > usual.idle_timeout) input.per_turn[index] = dials.perTurn(&history.player.stage, index);
        input.still[index] = 0;
        const turns = @as(f64, @floatFromInt(moved)) / whole;
        if (try history.turn(index, turns, input.per_turn[index])) any = true;
    }
    return any;
}
