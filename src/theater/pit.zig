//! The boxes that form the walls around the projector, for `seating.build`.
const size = @import("../constants/pit.zig");
const Part = @import("Part.zig");

const wall_top = size.height - size.cap.height;
const panel_count = size.panel.count;
const per_wall = 3 + panel_count;
/// The first of each wall are covered with carpet.
const carpeted_per_wall = 2;

const walls = [_][per_wall]Part{ side(-1), side(1), end(-1), end(1) };

pub const parts = withoutCarpet(walls[0]) ++ withoutCarpet(walls[1]) ++ withoutCarpet(walls[2]) ++ withoutCarpet(walls[3]);

/// These have a shader of their own. The last is the floor.
pub const carpets = walls[0][0..carpeted_per_wall].* ++ walls[1][0..carpeted_per_wall].* ++ walls[2][0..carpeted_per_wall].* ++ walls[3][0..carpeted_per_wall].* ++ [_]Part{
    .{ .height = size.carpet_half, .half = .{ size.half_width, size.half_depth, size.carpet_half }, .shade = size.shade.floor },
};
pub const floor = carpets.len - 1;

fn withoutCarpet(wall: [per_wall]Part) [per_wall - carpeted_per_wall]Part {
    return wall[carpeted_per_wall..].*;
}

/// The walls to the left and right are between the other two.
fn side(toward: f64) [per_wall]Part {
    return wallParts(.{ 0, toward }, size.half_width, .{ size.half_depth, size.half_depth + size.lining, size.half_depth });
}

fn end(toward: f64) [per_wall]Part {
    return wallParts(.{ toward, 0 }, size.half_depth, .{ size.half_width, size.half_width + size.thickness, size.outer_half_width });
}

/// A wall `away` from the middle. `toward` is its direction, to the back and to
/// the left; the lining, the wall, and the cap go as far as `reaches` to both
/// sides.
fn wallParts(toward: [2]f64, away: f64, reaches: [3]f64) [per_wall]Part {
    const Slab = struct { from: f64, to: f64, low: f64, high: f64, shade: f32 };
    const cap_middle = size.cap.width / 2.0;
    const slabs = [_]Slab{
        .{ .from = 0, .to = size.lining, .low = 0, .high = wall_top, .shade = size.shade.lining },
        .{ .from = size.lining, .to = size.thickness, .low = 0, .high = wall_top, .shade = size.shade.wall },
        .{ .from = 0, .to = size.cap.width, .low = wall_top, .high = size.height, .shade = size.shade.cap },
    };
    var made: [per_wall]Part = undefined;
    for (slabs, reaches, made[0..slabs.len]) |slab, reach, *part| {
        part.* = piece(toward, away + (slab.from + slab.to) / 2, (slab.to - slab.from) / 2, 0, reach, slab.low, slab.high, slab.shade);
    }
    const reach = reaches[2];
    const step = 2 * reach / panel_count;
    for (made[slabs.len..], 0..) |*part, i| {
        const middle = (@as(f64, @floatFromInt(i)) + 0.5) * step - reach;
        part.* = piece(toward, away + cap_middle, size.panel.half_width, middle, step / 2 - size.panel.gap, size.height, size.height + size.panel.height, size.shade.panel);
    }
    return made;
}

fn piece(toward: [2]f64, away: f64, half: f64, middle: f64, reach: f64, low: f64, high: f64, shade: f32) Part {
    const across = toward[0] != 0;
    const half_height: f32 = @floatCast((high - low) / 2);
    return .{
        .side = if (across) middle else toward[1] * away,
        .back = if (across) toward[0] * away else middle,
        .height = (low + high) / 2,
        .half = if (across) .{ @floatCast(reach), @floatCast(half), half_height } else .{ @floatCast(half), @floatCast(reach), half_height },
        .shade = shade,
    };
}
