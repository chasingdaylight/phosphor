//! The boxes that form the SunDials, which stand on the desk of the operator.
const std = @import("std");
const console = @import("../constants/console.zig");
const Part = @import("Part.zig");

const size = console.dials;
const s = @sin(size.lean);
const c = @cos(size.lean);
const middle = console.desk.height + size.half[1] * s + size.half[2] * c;

pub const parts = [_]Part{ onFace(0, 0, 0, size.half, size.body_shade), stand() } ++ knobs();

/// Boxes that together look round.
const round = blk: {
    var made: [7][2]f32 = undefined;
    for (&made, 0..) |*half, i| {
        const angle = (@as(f32, @floatFromInt(i)) + 0.5) / made.len * std.math.pi / 2.0;
        half.* = .{ @cos(angle), @sin(angle) };
    }
    break :blk made;
};
const knob_boxes = size.columns * size.rows * 2 * round.len;

fn knobs() [knob_boxes]Part {
    @setEvalBranchQuota(20_000);
    var made: [knob_boxes]Part = undefined;
    var n: usize = 0;
    for (0..size.columns) |column| {
        for (0..size.rows) |row| {
            const side = (@as(f64, @floatFromInt(column)) - @as(f64, size.columns - 1) / 2) * size.across;
            const along = (@as(f64, @floatFromInt(row)) - @as(f64, size.rows - 1) / 2) * size.along;
            const top = size.half[2] + size.disk.height;
            for (round) |shape| {
                made[n] = onFace(side, along, top - size.disk.height / 2.0, .{ shape[0] * size.disk.radius, shape[1] * size.disk.radius, size.disk.height / 2.0 }, size.disk.shade_of_disk);
                made[n + 1] = onFace(side, along, top + size.knob.height / 2.0, .{ shape[0] * size.knob.radius, shape[1] * size.knob.radius, size.knob.height / 2.0 }, size.knob.shade_of_knob);
                n += 2;
            }
        }
    }
    return made;
}

/// From the middle of the box: `along` down its face, and `up` out of it.
fn onFace(side: f64, along: f64, up: f64, half: [3]f32, light: f32) Part {
    return .{ .side = size.side + side, .back = size.back + along * c + up * s, .height = middle + up * c - along * s, .half = half, .lean = size.lean, .shade = light, .tint = size.tint };
}

/// The leg goes from the rear of the box down to the desk behind it.
fn stand() Part {
    const top = onFace(0, -size.stand.at * size.half[1], -size.half[2], @splat(0), 0);
    const leg_length: f32 = @floatCast((top.height - console.desk.height) / @cos(size.stand.lean));
    return .{
        .side = size.side,
        .back = top.back - leg_length / 2 * @sin(size.stand.lean),
        .height = console.desk.height + leg_length / 2 * @cos(size.stand.lean),
        .half = .{ size.stand.half_width, size.stand.half_thickness, leg_length / 2 },
        .lean = size.stand.lean,
        .shade = size.stand.shade_of_leg,
        .tint = size.tint,
    };
}
