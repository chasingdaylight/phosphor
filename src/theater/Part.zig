//! A box of the furniture: a part of a seat, the projector, the pit, or the
//! desk of the operator.
const Block = @import("../gpu/shared.zig").Block;

const Part = @This();

/// To the left of a visitor facing the front, toward the back, and up from
/// the floor.
side: f64 = 0,
back: f64 = 0,
height: f64,
half: [3]f32,
/// Radians that the top leans toward the back, and then that the box turns
/// about its middle, as `Place.yaw`.
lean: f32 = 0,
turn: f32 = 0,
shade: f32,
tint: [3]f32 = @splat(1),

/// Where a piece of furniture stands. `yaw` 0 faces the front (-y) and turns
/// counterclockwise seen from above.
pub const Place = struct { x: f64 = 0, y: f64 = 0, yaw: f64 = 0 };

/// The part of something that is itself moved and turned.
pub fn moved(part: Part, side: f64, back: f64, turn: f32) Part {
    var made = part;
    made.side = side + part.side * @cos(turn) - part.back * @sin(turn);
    made.back = back + part.side * @sin(turn) + part.back * @cos(turn);
    made.turn += turn;
    return made;
}

pub fn toBlock(part: Part, place: Place, floor: f64) Block {
    return .{
        .center = .{
            @floatCast(place.x + part.side * @cos(place.yaw) - part.back * @sin(place.yaw)),
            @floatCast(place.y + part.side * @sin(place.yaw) + part.back * @cos(place.yaw)),
            @floatCast(floor + part.height),
        },
        .yaw = @floatCast(place.yaw + part.turn),
        .half = part.half,
        .shade = part.shade,
        .tint = part.tint,
        .lean = part.lean,
    };
}
