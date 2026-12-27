//! Galaxies in dots, about a meter in size, to be scaled. The dots are random
//! but always the same, in the shapes of `../constants/galaxies.zig`.
const std = @import("std");
const shapes = @import("../constants/galaxies.zig");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};
const meter = Pen.meter;

/// The plane of a disk.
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
    /// Shares of the dots; the rest are spread over the disk.
    bulge: f64,
    arms: f64,
    arm_count: u32 = 2,
    /// The middle in the plane, in meters.
    center: [2]f64 = .{ 0, 0 },
    /// Meters from the center to the two ends of the arms, and to that of the
    /// bar.
    arm_start: f64,
    radius: f64,
    bar: f64 = 0,
    bulge_size: f64,
    /// 0 is an even bell curve; higher is denser in the middle.
    bulge_density: f64 = 0.3,
    /// Ratio of the other two sizes of the bulge to the first.
    bulge_flatness: f64 = 0.6,
    /// Share of the bulge dots, if there is a bar.
    bar_share: f64 = 0.7,
    /// Direction of the bar in the plane, and of the start of the first arm, in
    /// turns from the first axis.
    bar_heading: f64 = 0,
    heading: f64 = 0,
    /// From the inner to the outer end of an arm; below 0 is the other way
    /// around.
    turns: f64,
    /// Radians across an arm: at its inner end, and how much more at the outer.
    arm_width: f64 = 0.10,
    arm_widening: f64 = 0.06,
    /// Outward from the arm, as a part of the distance from the center.
    arm_spread: f64 = 0.05,
    thickness: f64,
    dimmest: f32 = 1,

    fn place(it: Spiral, across: f64, along: f64, off: f64) vec.Vec {
        return it.plane.place(it.center[0] + across, it.center[1] + along, off);
    }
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
    const bar_heading = std.math.tau * it.bar_heading;
    for (0..it.dots) |_| {
        pen.brightness = it.dimmest + (1 - it.dimmest) * random.float(f32);
        const share = random.float(f64);
        const off = it.thickness * random.floatNorm(f64);
        if (share < it.bulge) {
            const size = it.bulge_size * std.math.pow(f64, random.float(f64), it.bulge_density);
            // The bar is a drawn-out part of the bulge.
            const along = if (it.bar > 0 and random.float(f64) < it.bar_share) it.bar * (2 * random.float(f64) - 1) else size * random.floatNorm(f64);
            const across = size * it.bulge_flatness * random.floatNorm(f64);
            const up = size * it.bulge_flatness * random.floatNorm(f64);
            try pen.dot(vec.scale(it.place(along * @cos(bar_heading) - across * @sin(bar_heading), along * @sin(bar_heading) + across * @cos(bar_heading), up), meter));
            continue;
        }
        if (share < it.bulge + it.arms) {
            const t = @sqrt(random.float(f64));
            const arm: f64 = @floatFromInt(random.uintLessThan(u32, it.arm_count));
            const count: f64 = @floatFromInt(it.arm_count);
            // A logarithmic spiral, looser toward the outside.
            const radius = it.arm_start * std.math.pow(f64, it.radius / it.arm_start, t);
            const angle = heading + std.math.tau * (arm / count + it.turns * t) + (it.arm_width + it.arm_widening * t) * near(random);
            const spread = radius * (1 + it.arm_spread * near(random));
            try pen.dot(vec.scale(it.place(spread * @cos(angle), spread * @sin(angle), off), meter));
            continue;
        }
        const radius = @min(it.radius, -shapes.disk_fall * it.radius * @log(1 - random.float(f64)));
        const angle = std.math.tau * random.float(f64);
        try pen.dot(vec.scale(it.place(radius * @cos(angle), radius * @sin(angle), off), meter));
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
        for (&place, knot.center, knot.size) |*part, middle, size| part.* = meter * (middle + size * near(random));
        try pen.dot(place);
    };
    return pen.finish();
}

/// A bell curve, but never far off.
fn near(random: std.Random) f64 {
    while (true) {
        const off = random.floatNorm(f64);
        if (@abs(off) < 2.5) return off;
    }
}

/// A unit vector, all directions equally likely.
pub fn anyWay(random: std.Random) vec.Vec {
    const height = 2 * random.float(f64) - 1;
    return vec.direction(std.math.tau * random.float(f64), std.math.asin(height));
}
