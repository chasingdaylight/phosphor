//! The boxes that form the projector, for `seating.build`.
const size = @import("../constants/projector.zig");
const mark = @import("../constants/projector_mark.zig");
const Part = @import("Part.zig");

const wide = size.half_width;
const deep = size.half_depth;
const neck = size.neck_inset;
const door = size.door;
const foot = size.foot;
const foot_side = wide - foot.inset;
const foot_back = deep - foot.inset;

pub const parts = [_]Part{
    slab(foot.height, size.body_top, wide, deep, size.shade.body),
    slab(size.body_top, size.plate_bottom, wide - neck, deep - neck, size.shade.neck),
    slab(size.plate_bottom, size.plate_top, wide, deep, size.shade.plate),
    front(-1),
    front(1),
    flank(-mark.toward),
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
pub const marked_door = flank(mark.toward);
pub const lens = slab(size.plate_top + size.lens_gap, size.plate_top + size.lens_height, size.hole_radius, size.hole_radius, 0);

/// Around the middle, from one height to another.
fn slab(from: f64, to: f64, x: f32, y: f32, shade: f32) Part {
    return .{ .height = (from + to) / 2, .half = .{ x, y, @floatCast((to - from) / 2) }, .shade = shade };
}

fn front(toward: f64) Part {
    var part = slab(door.bottom, door.top, wide - door.inset, door.thickness / 2.0, size.shade.door);
    part.back = toward * (deep + door.thickness / 2.0);
    return part;
}

fn flank(toward: f64) Part {
    var part = slab(door.bottom, door.top, door.thickness / 2.0, deep - door.inset, size.shade.door);
    part.side = toward * (wide + door.thickness / 2.0);
    return part;
}

fn edge(left: f64, behind: f64) Part {
    var part = slab(door.bottom, size.body_top, size.edge.half, size.edge.half, size.shade.edge);
    part.side = left * wide;
    part.back = behind * deep;
    return part;
}

fn leg(side: f64, back: f64) Part {
    var part = slab(0, foot.height, foot.half, foot.half, size.shade.foot);
    part.side = side;
    part.back = back;
    return part;
}
