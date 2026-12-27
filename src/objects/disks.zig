//! Disks of parallel lines, for the Sun, the Moon and planets. They stand
//! in the plane of x and z.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};
const meter = Pen.meter;

pub const Disk = struct {
    /// In meters.
    radius: f64,
    lines: u32,
    /// Lines the other way too.
    crossed: bool = false,
    /// It waxes with the parameter: at 0 it is new, at 1 full.
    phased: bool = false,
};

pub fn make(gpa: std.mem.Allocator, disk: Disk) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const radius = disk.radius * meter;
    const count: f64 = @floatFromInt(disk.lines);
    for (0..disk.lines) |i| {
        // In the middle of a strip of its own.
        const height = 1 - (2 * @as(f64, @floatFromInt(i)) + 1) / count;
        const half = @sqrt(1 - height * height) * radius;
        const z = height * radius;
        if (disk.phased) {
            // The terminator is an ellipse, so all lines grow alike.
            try pen.growing(.{ -half, 0, z }, .{ half, 0, z });
            continue;
        }
        try pen.line(.{ -half, 0, z }, .{ half, 0, z });
        if (disk.crossed) try pen.line(.{ z, 0, -half }, .{ z, 0, half });
    }
    return pen.finish();
}
