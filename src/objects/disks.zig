//! Disks of parallel lines in the x-z plane, for the Sun, the Moon, and the
//! planets.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};
const meter = Pen.meter;

pub const Disk = struct {
    /// In meters.
    radius: f64,
    lines: u32,
    /// The outermost lines are a whole spacing from the edge, not half.
    inset: bool = false,
    /// Also lines the other way.
    crossed: bool = false,
    /// It waxes with the parameter: new at 0, full at 1.
    phased: bool = false,
};

pub fn make(gpa: std.mem.Allocator, disk: Disk) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const radius = disk.radius * meter;
    const count: f64 = @floatFromInt(disk.lines);
    for (0..disk.lines) |i| {
        const at: f64 = @floatFromInt(i);
        // Otherwise, each line is in the middle of its own strip.
        const height = 1 - if (disk.inset) 2 * (at + 1) / (count + 1) else (2 * at + 1) / count;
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
