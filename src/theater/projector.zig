//! The boxes that form the projector, for `seating.build`.
const size = @import("../constants/projector.zig");
const projector_mark = @import("../constants/projector_mark.zig");
const Part = @import("Part.zig");

const half_width = size.half_width;
const half_depth = size.half_depth;
const neck = size.neck_inset;
const door = size.door;
const foot = size.foot;
const foot_side = half_width - foot.inset;
const foot_back = half_depth - foot.inset;

pub const parts = [_]Part{
    slab(foot.height, size.body_top, half_width, half_depth, size.shade.body),
    slab(size.body_top, size.plate_bottom, half_width - neck, half_depth - neck, size.shade.neck),
    slab(size.plate_bottom, size.plate_top, half_width, half_depth, size.shade.plate),
    frontDoor(-1),
    frontDoor(1),
    sideDoor(-projector_mark.toward),
    edge(-1, -1),
    edge(-1, 1),
    edge(1, -1),
    edge(1, 1),
    leg(-foot_side, -foot_back),
    leg(-foot_side, foot_back),
    leg(foot_side, -foot_back),
    leg(foot_side, foot_back),
};

/// These have shaders of their own: the door with the mark, and the box that
/// holds the lens and its cover.
pub const marked_door = sideDoor(projector_mark.toward);
pub const lens = slab(size.plate_top + size.lens_gap, size.plate_top + size.lens_height, size.hole_radius, size.hole_radius, 0);

/// Around the middle, from one height to another.
fn slab(from: f64, to: f64, x: f32, y: f32, shade: f32) Part {
    return .{ .height = (from + to) / 2, .half = .{ x, y, @floatCast((to - from) / 2) }, .shade = shade };
}

fn frontDoor(toward: f64) Part {
    var part = slab(door.bottom, door.top, half_width - door.inset, door.thickness / 2.0, size.shade.door);
    part.back = toward * (half_depth + door.thickness / 2.0);
    return part;
}

fn sideDoor(toward: f64) Part {
    var part = slab(door.bottom, door.top, door.thickness / 2.0, half_depth - door.inset, size.shade.door);
    part.side = toward * (half_width + door.thickness / 2.0);
    return part;
}

fn edge(left: f64, behind: f64) Part {
    var part = slab(door.bottom, size.body_top, size.edge.half, size.edge.half, size.shade.edge);
    part.side = left * half_width;
    part.back = behind * half_depth;
    return part;
}

fn leg(side: f64, back: f64) Part {
    var part = slab(0, foot.height, foot.half, foot.half, size.shade.foot);
    part.side = side;
    part.back = back;
    return part;
}
