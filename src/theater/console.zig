//! The boxes that form the desk of the operator and what is on it, for
//! `seating.build`.
const size = @import("../constants/console.zig");
const desk_chair = @import("../constants/desk_chair.zig");
const computer = @import("computer.zig").parts;
const dials = @import("dial_box.zig").parts;
const onDesk = @import("on_desk.zig").onDesk;
const workstation = @import("workstation.zig").parts;
const Part = @import("Part.zig");
const Settings = @import("Settings.zig");

const wall = size.wall;
const desk = size.desk;
const shade = size.shade;

pub const parts = furniture ++ previewCase() ++ workstation ++ dials ++ computer ++ board() ++ rack();

/// The front of the round monitor, which a shader of its own draws.
pub const preview_front = previewPart(size.preview.half[1] + size.preview.front, .{ size.preview.half[0], size.preview.front, size.preview.half[2] }, shade.case);

/// How far behind the middle of the theater the desk is. Null if there is none:
/// it goes with the rows, and needs room.
pub fn deskDistance(settings: Settings) ?f64 {
    if (settings.seats != .rows) return null;
    // The wall of the theater curves inward below the rim.
    const floor = @sqrt(@max(settings.radius() * settings.radius() - settings.rim * settings.rim, 0));
    const back = floor - size.room;
    return if (back < size.min_distance) null else back;
}

const furniture = straight(size.right_end, size.bend) ++ wing() ++ chair();

fn chair() [desk_chair.pieces.len]Part {
    var made: [desk_chair.pieces.len]Part = undefined;
    for (desk_chair.pieces, &made) |piece, *part| {
        part.* = .{ .back = size.seat.back + piece.back, .height = piece.height, .half = piece.half, .lean = piece.lean, .shade = piece.shade };
    }
    return made;
}

/// The wall, its ledge, and the desk top behind it, from one side to another.
fn straight(from: f64, to: f64) [3]Part {
    const middle = (from + to) / 2;
    const half: f32 = @floatCast((to - from) / 2);
    return .{
        .{ .side = middle, .height = wall.height / 2.0, .half = .{ half + wall.thickness / 2.0, wall.thickness / 2.0, wall.height / 2.0 }, .shade = shade.wall },
        .{ .side = middle, .height = wall.height + size.ledge.height / 2.0, .half = .{ half + size.ledge.half_depth * @tan(size.wing.turn / 2.0), size.ledge.half_depth, size.ledge.height / 2.0 }, .shade = shade.ledge },
        .{ .side = middle, .back = desk.depth / 2.0, .height = desk.height - desk.thickness / 2.0, .half = .{ half, desk.depth / 2.0, desk.thickness / 2.0 }, .shade = shade.desk },
    };
}

fn wing() [3]Part {
    var made = straight(0, size.wing.length);
    for (&made) |*part| part.* = onWing(part.*);
    return made;
}

/// Places a part given by its `side` from the bend.
fn onWing(part: Part) Part {
    return part.moved(size.bend, 0, size.wing.turn);
}

fn previewPart(back: f64, half: [3]f32, light: f32) Part {
    const it = size.preview;
    return onDesk(0, back, 0, half, light, size.beige).moved(it.side, it.back, it.turn);
}

fn previewCase() [1]Part {
    return .{previewPart(0, size.preview.half, shade.case)};
}

fn board() [1 + size.board.rows * size.board.columns]Part {
    @setEvalBranchQuota(10_000);
    const it = size.board;
    var made: [1 + it.rows * it.columns]Part = undefined;
    made[0] = onWing(onDesk(it.side, it.back, 0, it.half, shade.dark, @splat(1)));
    const column_pitch = 2 * it.share * it.half[0] / @as(f64, it.columns);
    const row_pitch = 2 * it.share * it.half[1] / @as(f64, it.rows);
    for (made[1..], 0..) |*part, i| {
        const side = (@as(f64, @floatFromInt(i % it.columns)) - @as(f64, it.columns - 1) / 2) * column_pitch;
        const back = (@as(f64, @floatFromInt(i / it.columns)) - @as(f64, it.rows - 1) / 2) * row_pitch;
        part.* = onWing(onDesk(it.side + side, it.back + back, 2 * it.half[2], it.button, shade.button, size.red));
    }
    return made;
}

fn rack() [1 + 2 * size.rack.units]Part {
    const it = size.rack;
    var made: [1 + 2 * it.units]Part = undefined;
    made[0] = .{ .side = it.side, .back = it.back, .height = it.half[2], .half = it.half, .shade = shade.dark };
    const front = it.back + it.half[1];
    for (0..it.units) |i| {
        const height = 2 * it.half[2] - it.first - @as(f64, @floatFromInt(i)) * it.pitch;
        made[1 + 2 * i] = .{ .side = it.side, .back = front, .height = height, .half = .{ it.half[0] - it.inset, it.half_depth, it.half_height }, .shade = it.unit_shade, .tint = it.tints[i % it.tints.len] };
        made[2 + 2 * i] = .{ .side = it.side + it.display.side, .back = front + it.display.out, .height = height, .half = it.display.half, .shade = shade.button, .tint = size.red };
    }
    return made;
}
