//! Simple figures. Shows scale and turn them, so they have the sizes and
//! planes that shows expect.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};
const meter = Pen.meter;

/// One dot, a meter from the origin.
pub fn dot(gpa: std.mem.Allocator) Error!Model {
    return oneDot(gpa, meter);
}

/// The same on the other side.
pub fn dotOpposite(gpa: std.mem.Allocator) Error!Model {
    return oneDot(gpa, -meter);
}

pub fn dotAtOrigin(gpa: std.mem.Allocator) Error!Model {
    return oneDot(gpa, 0);
}

fn oneDot(gpa: std.mem.Allocator, x: f64) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    try pen.dot(.{ x, 0, 0 });
    return pen.finish();
}

/// Six arms with a gap in the middle, in light years.
const arm = struct {
    const from = 0.5;
    const to = 5;
};

pub fn cross(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    for (0..3) |axis| for ([_]f64{ 1, -1 }) |sign| {
        var ends: [2][3]f64 = @splat(@splat(0));
        ends[0][axis] = sign * arm.from;
        ends[1][axis] = sign * arm.to;
        try pen.line(ends[0], ends[1]);
    };
    return pen.finish();
}

/// With edges one meter long.
pub fn cube(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const half = 0.5 * meter;
    for (0..3) |axis| for ([_][2]f64{ .{ -1, -1 }, .{ -1, 1 }, .{ 1, 1 }, .{ 1, -1 } }) |signs| {
        var ends: [2][3]f64 = undefined;
        for (&ends, [_]f64{ -half, half }) |*end, along| {
            end[axis] = along;
            end[(axis + 1) % 3] = signs[0] * half;
            end[(axis + 2) % 3] = signs[1] * half;
        }
        try pen.line(ends[0], ends[1]);
    };
    return pen.finish();
}

/// A ball one meter across: 15 circles through its poles and 20 of latitude,
/// none of them the equator.
pub fn sphere(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const radius = 0.5 * meter;
    const meridians = 15;
    const parallels = 20;
    for (0..meridians) |i| {
        const angle = std.math.pi * @as(f64, @floatFromInt(i)) / meridians;
        try pen.circle(.{ 0, 0, 0 }, .{ radius * @cos(angle), radius * @sin(angle), 0 }, .{ 0, 0, radius }, 45);
    }
    for (1..parallels + 1) |i| {
        const angle = std.math.pi * (@as(f64, @floatFromInt(i)) / (parallels + 1) - 0.5);
        const around = radius * @cos(angle);
        try pen.circle(.{ 0, 0, radius * @sin(angle) }, .{ around, 0, 0 }, .{ 0, around, 0 }, 30);
    }
    return pen.finish();
}

/// The path of a planet: a circle with a radius of one meter, to be scaled.
pub fn orbit(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    try pen.circle(.{ 0, 0, 0 }, .{ meter, 0, 0 }, .{ 0, 0, meter }, 100);
    return pen.finish();
}

/// In light years.
const meteor_length = 0.75;

/// The trail of a meteor: bright at the origin, where the meteor is, and
/// fading along +x.
pub fn meteor(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    pen.brightness = 0;
    try pen.move(.{ meteor_length, 0, 0 });
    pen.brightness = 1;
    try pen.draw(.{ 0, 0, 0 });
    return pen.finish();
}
