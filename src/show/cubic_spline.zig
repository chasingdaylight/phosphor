//! The slopes of a cubic spline at its knots.
const vec = @import("../render/vec.zig");

/// One piece of a spline: how long it is, and how fast it rises on average.
pub const Piece = struct { span: f64, slope: vec.Vec };

/// Finds the slopes at the knots of the cubic spline with these pieces.
/// `Knot` has the fields `slope` and `share`, which this sets; `piece` gives
/// the piece between two knots. There are two knots or more. An end without
/// a slope is straight.
pub fn solve(comptime Knot: type, knots: []Knot, start: ?vec.Vec, finish: ?vec.Vec, comptime piece: fn (Knot, Knot) Piece) void {
    const end = knots.len - 1;
    knots[0].share = if (start == null) 0.5 else 0;
    knots[0].slope = start orelse vec.scale(piece(knots[0], knots[1]).slope, 1.5);
    for (1..end) |i| {
        const old, const new = .{ piece(knots[i - 1], knots[i]), piece(knots[i], knots[i + 1]) };
        const pivot = 2 * (old.span + new.span) - new.span * knots[i - 1].share;
        const sum = vec.scale(vec.add(vec.scale(old.slope, new.span), vec.scale(new.slope, old.span)), 3);
        knots[i].share = old.span / pivot;
        knots[i].slope = vec.scale(vec.sub(sum, vec.scale(knots[i - 1].slope, new.span)), 1 / pivot);
    }
    knots[end].slope = finish orelse blk: {
        const last_slope = piece(knots[end - 1], knots[end]).slope;
        break :blk vec.scale(vec.sub(vec.scale(last_slope, 3), knots[end - 1].slope), 1 / (2 - knots[end - 1].share));
    };
    var i = end;
    while (i > 0) {
        i -= 1;
        knots[i].slope = vec.sub(knots[i].slope, vec.scale(knots[i + 1].slope, knots[i].share));
    }
}
