//! Galaxies in dots, about a meter in size, to be scaled. They are drawn by
//! chance, but always the same way: our own, from no survey or picture.
const std = @import("std");
const shapes = @import("../constants/galaxies.zig");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};
const meter = Pen.meter;

/// The plane that a disk lies in.
pub const Plane = enum {
    xz,
    yz,

    fn place(plane: Plane, across: f64, along: f64, off: f64) vec.Vec {
        return switch (plane) {
            .xz => .{ across, off, along },
            .yz => .{ off, across, along },
        };
    }
};

pub const Spiral = struct {
    seed: u64,
    plane: Plane,
    dots: u32,
    /// Shares of the dots; the rest is spread over the disk.
    bulge: f64,
    arms: f64,
    arm_count: u32 = 2,
    /// Meters, from the center to the end of the arms and of the bar.
    radius: f64,
    bar: f64 = 0,
    bulge_size: f64,
    /// Of the bulge's other two sizes to the first.
    bulge_flatness: f64 = 0.6,
    /// Of the dots of the bulge, if there is a bar.
    bar_share: f64 = 0.7,
    /// Which way the bar lies in the plane, in turns from its first axis.
    heading: f64 = 0,
    /// From the inner to the outer end of an arm; less than 0 is the other
    /// way around.
    turns: f64,
    /// Across an arm in radians, at its inner end and how much more at the
    /// outer.
    arm_width: f64 = 0.10,
    arm_widening: f64 = 0.06,
    thickness: f64,
    dimmest: f32 = 1,
};

pub fn spiral(gpa: std.mem.Allocator) Error!Model {
    return make(gpa, shapes.spiral);
}

pub fn barred(gpa: std.mem.Allocator) Error!Model {
    return make(gpa, shapes.barred);
}

pub fn milkyWay(gpa: std.mem.Allocator) Error!Model {
    return make(gpa, shapes.milky_way);
}

fn make(gpa: std.mem.Allocator, it: Spiral) Error!Model {
    var source: std.Random.DefaultPrng = .init(it.seed);
    const random = source.random();
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const heading = std.math.tau * it.heading;
    for (0..it.dots) |_| {
        pen.brightness = it.dimmest + (1 - it.dimmest) * random.float(f32);
        const share = random.float(f64);
        const off = it.thickness * random.floatNorm(f64);
        if (share < it.bulge) {
            const size = it.bulge_size;
            // The bar is a part of the bulge, drawn out.
            const along = if (it.bar > 0 and random.float(f64) < it.bar_share) it.bar * (2 * random.float(f64) - 1) else size * random.floatNorm(f64);
            const across = size * it.bulge_flatness * random.floatNorm(f64);
            const up = size * it.bulge_flatness * random.floatNorm(f64);
            try pen.dot(vec.scale(it.plane.place(along * @cos(heading) - across * @sin(heading), along * @sin(heading) + across * @cos(heading), up), meter));
            continue;
        }
        if (share < it.bulge + it.arms) {
            const inner = if (it.bar > 0) it.bar else shapes.arm_start * it.radius;
            const t = @sqrt(random.float(f64));
            const arm: f64 = @floatFromInt(random.uintLessThan(u32, it.arm_count));
            const count: f64 = @floatFromInt(it.arm_count);
            // A logarithmic spiral, looser to the outside.
            const radius = inner * std.math.pow(f64, it.radius / inner, t);
            const angle = heading + std.math.tau * (arm / count + it.turns * t) + (it.arm_width + it.arm_widening * t) * random.floatNorm(f64);
            const spread = radius * (1 + shapes.arm_spread * random.floatNorm(f64));
            try pen.dot(vec.scale(it.plane.place(spread * @cos(angle), spread * @sin(angle), off), meter));
            continue;
        }
        const radius = @min(it.radius, -shapes.disk_fall * it.radius * @log(1 - random.float(f64)));
        const angle = std.math.tau * random.float(f64);
        try pen.dot(vec.scale(it.plane.place(radius * @cos(angle), radius * @sin(angle), off), meter));
    }
    return pen.finish();
}

pub fn elliptical(gpa: std.mem.Allocator) Error!Model {
    const it = shapes.elliptical;
    var source: std.Random.DefaultPrng = .init(it.seed);
    const random = source.random();
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    for (0..it.dots) |_| {
        pen.brightness = it.dimmest + (1 - it.dimmest) * random.float(f32);
        // Dense in the middle, thin at the edge.
        const radius = std.math.pow(f64, random.float(f64), it.density);
        const way = anyWay(random);
        try pen.dot(.{ meter * radius * it.axes[0] * way[0], meter * radius * it.axes[1] * way[1], meter * radius * it.axes[2] * way[2] });
    }
    return pen.finish();
}

pub const Knot = struct { dots: u32, center: vec.Vec, size: vec.Vec };

pub fn irregular(gpa: std.mem.Allocator) Error!Model {
    var source: std.Random.DefaultPrng = .init(shapes.irregular_seed);
    const random = source.random();
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    for (shapes.irregular) |knot| for (0..knot.dots) |_| {
        var place: vec.Vec = undefined;
        for (&place, knot.center, knot.size) |*part, middle, size| part.* = meter * (middle + size * random.floatNorm(f64));
        try pen.dot(place);
    };
    return pen.finish();
}

/// A unit vector, no direction being likelier than another.
pub fn anyWay(random: std.Random) vec.Vec {
    const height = 2 * random.float(f64) - 1;
    return vec.direction(std.math.tau * random.float(f64), std.math.asin(height));
}
