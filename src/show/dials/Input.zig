//! Where dials outside the program, like a dial box on a serial line,
//! report their turns. Any thread may call `add`; the one that runs the
//! show calls `apply` for each picture. Only movement counts, not where a
//! dial stands: what reads a device that tells positions takes the
//! difference, and drops the first after connecting.
const std = @import("std");
const usual = @import("../../constants/dials.zig");
const Dials = @import("Dials.zig");
const Stage = @import("../Stage.zig");

const Input = @This();

/// Parts of a turn that are kept.
const whole = 1 << 16;

/// Turned since the last `apply`, clockwise. Sums, so that a slow picture
/// loses nothing and there is no queue to overflow.
turned: [usual.count]std.atomic.Value(i64) = @splat(.init(0)),
/// How far a turn goes, from the first movement until the dial rests, so
/// that turning back undoes it. Only for `apply`.
per_turn: [usual.count]f64 = @splat(0),
still: [usual.count]f64 = @splat(std.math.inf(f64)),

/// Dial `index`, from 0 down the first column and then the second, was
/// turned by `counts`, clockwise if positive, of which `a_turn` make one.
/// A dial that does not exist is ignored.
pub fn add(input: *Input, index: usize, counts: i32, a_turn: u16) void {
    if (index >= usual.count or a_turn == 0) return;
    _ = input.turned[index].fetchAdd(@divTrunc(@as(i64, counts) * whole, a_turn), .monotonic);
}

/// Turns the dials by what came in; `seconds` have passed since the last
/// time. True if the picture is another. What comes while the dials are
/// off is dropped.
pub fn apply(input: *Input, dials: *Dials, stage: *Stage, seconds: f64) bool {
    var any = false;
    for (0..usual.count) |index| {
        input.still[index] += seconds;
        const moved = input.turned[index].swap(0, .monotonic);
        if (moved == 0) continue;
        if (input.still[index] > usual.rest) input.per_turn[index] = dials.perTurn(stage, index);
        input.still[index] = 0;
        const turns = @as(f64, @floatFromInt(moved)) / whole;
        if (dials.turn(stage, index, turns, input.per_turn[index])) any = true;
    }
    return any;
}
