//! The boxes that form the computer of the operator and what is on it.
const size = @import("../constants/computer.zig");
const console = @import("../constants/console.zig");
const onDesk = @import("on_desk.zig").onDesk;
const Part = @import("Part.zig");
const Patch = @import("ComputerPatch.zig");

const shade = console.shade;
const plain = [3]f32{ 1, 1, 1 };
const front = size.back + size.half_depth;
const unit_width = 2 * size.half_width / size.units_wide;
const unit_height = size.height / size.units_high;

pub const parts = case ++ feet ++ patches() ++ holes() ++ stack();

const lower_height = (size.units_high - size.lower) * unit_height;
const case = [_]Part{
    onDesk(size.side, size.back - size.inset / 2.0, 0, .{ size.half_width - size.inset, size.half_depth - size.inset / 2.0, lower_height / 2.0 }, size.lower_shade, console.beige),
    onDesk(size.side, size.back, lower_height, .{ size.half_width, size.half_depth, (size.height - lower_height) / 2.0 }, shade.case, console.beige),
};

const feet = [_]Part{ foot(size.foot.wide / 2.0), foot(size.units_wide - size.foot.wide / 2.0) };

fn foot(x: f64) Part {
    const half = [3]f32{ size.foot.wide / 2.0 * unit_width + size.foot.wider, size.foot.depth / 2.0, lower_height / 2.0 };
    return onDesk(sideOf(x), front + size.foot.out - half[1], 0, half, shade.pad, console.lilac);
}

/// `x` is right from the left edge of the front, and so to the left of `side`.
fn sideOf(x: f64) f64 {
    return size.side + size.half_width - x * unit_width;
}

fn patches() [size.patches.len]Part {
    var made: [size.patches.len]Part = undefined;
    for (size.patches, &made) |patch, *part| part.* = onFront(patch, front);
    return made;
}

fn onFront(patch: Patch, from: f64) Part {
    const light: f32, const tint = size.look(patch.color);
    const depth = patch.out * size.step;
    return onDesk(sideOf((patch.x[0] + patch.x[1]) / 2.0), from + depth / 2, (size.units_high - patch.y[1]) * unit_height, .{ (patch.x[1] - patch.x[0]) / 2 * unit_width, depth / 2, (patch.y[1] - patch.y[0]) / 2 * unit_height }, light, tint);
}

fn holes() [size.holes.rows * size.holes.columns]Part {
    @setEvalBranchQuota(20_000);
    const it = size.holes;
    var made: [it.rows * it.columns]Part = undefined;
    for (&made, 0..) |*part, i| {
        const row: f32 = @floatFromInt(i / it.columns);
        const shift: f32 = if (i / it.columns % 2 == 0) 0 else 0.5;
        const x = it.first + (@as(f32, @floatFromInt(i % it.columns)) + shift) * it.pitch;
        const y = it.top + row * it.row;
        part.* = onFront(.{ .x = .{ x - it.half, x + it.half }, .y = .{ y - it.half, y + it.half }, .color = .dark }, front - size.inset);
    }
    return made;
}

fn stackCount() usize {
    var sum: usize = 0;
    for (size.stack) |box| sum += 1 + box.fittings.len;
    return sum;
}

fn stack() [stackCount()]Part {
    var made: [stackCount()]Part = undefined;
    var n: usize = 0;
    var up: f64 = size.height;
    for (size.stack) |box| {
        const side = size.side + box.at[0];
        const back = size.back + box.at[1];
        made[n] = onDesk(side, back, up, box.half, box.shade, box.tint);
        n += 1;
        for (box.fittings) |fitting| {
            const half = [3]f32{ fitting.half[0], size.fitting_half_depth, fitting.half[1] };
            made[n] = onDesk(side + fitting.at[0], back + box.half[1], up + box.half[2] + fitting.at[1] - half[2], half, fitting.shade, fitting.tint);
            n += 1;
        }
        up += 2 * box.half[2];
    }
    return made;
}
