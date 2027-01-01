//! The boxes of a seat of the audience.
const shape = @import("../constants/theater.zig").chair;
const Part = @import("Part.zig");

pub const parts = shape.base ++ back() ++ shape.sides;

fn back() [shape.back.len]Part {
    var made: [shape.back.len]Part = undefined;
    for (&made, shape.back) |*part, it| part.* = it.toPart(shape.hinge, shape.recline, shape.blue);
    return made;
}
