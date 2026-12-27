//! Where the seats are, and the boxes they and the projector are made
//! of.
const std = @import("std");
const sizes = @import("../constants/theater.zig");
const Block = @import("../gpu/shared.zig").Block;
const Settings = @import("Theater.zig").Settings;

pub const Plan = enum {
    /// All facing the front.
    rows,
    /// Circles that face the projector.
    rings,
    none,
};

/// `yaw` 0 faces the front (-y); it turns counterclockwise from above.
pub const Seat = struct { x: f64, y: f64, yaw: f64 };

pub fn build(gpa: std.mem.Allocator, settings: Settings, seats: *std.ArrayList(Seat), blocks: *std.ArrayList(Block)) error{OutOfMemory}!void {
    seats.clearRetainingCapacity();
    blocks.clearRetainingCapacity();
    const most = settings.radius() - sizes.wall_room;
    switch (settings.seats) {
        .none => {},
        .rows => {
            // The front quarter is left to the presenter.
            var y = -sizes.first_row * settings.radius();
            while (y <= most) : (y += sizes.row_depth) {
                var x: f64 = sizes.aisle + sizes.seat_width / 2.0;
                while (std.math.hypot(x, y) <= most) : (x += sizes.seat_width) {
                    if (std.math.hypot(x, y) < sizes.middle_room) continue;
                    try seats.append(gpa, .{ .x = -x, .y = y, .yaw = 0 });
                    try seats.append(gpa, .{ .x = x, .y = y, .yaw = 0 });
                }
            }
        },
        .rings => {
            var ring: f64 = sizes.middle_room + sizes.first_ring;
            while (ring <= most) : (ring += sizes.row_depth) {
                const around = 2 * std.math.pi * ring;
                const count: usize = @intFromFloat(around / sizes.seat_width);
                for (0..count) |i| {
                    const angle = (@as(f64, @floatFromInt(i)) + 0.5) / @as(f64, @floatFromInt(count)) * 2 * std.math.pi;
                    const x = ring * @cos(angle);
                    const y = ring * @sin(angle);
                    // Ways in from both sides.
                    if (@abs(y) < sizes.aisle) continue;
                    try seats.append(gpa, .{ .x = x, .y = y, .yaw = std.math.atan2(-x, y) });
                }
            }
        },
    }
    for (seats.items) |seat| {
        const floor = settings.slope() * seat.y;
        for (sizes.chair) |part| try blocks.append(gpa, part.at(seat, floor));
    }
    for (sizes.projector) |part| try blocks.append(gpa, part.at(.{ .x = 0, .y = 0, .yaw = part.turn }, 0));
}

pub const Part = struct {
    /// Toward the back, and up from the floor.
    back: f64 = 0,
    height: f64,
    half: [3]f32,
    shade: f32,
    turn: f64 = 0,

    fn at(part: Part, seat: Seat, floor: f64) Block {
        return .{
            .center = .{
                @floatCast(seat.x - part.back * @sin(seat.yaw)),
                @floatCast(seat.y + part.back * @cos(seat.yaw)),
                @floatCast(floor + part.height),
            },
            .yaw = @floatCast(seat.yaw),
            .half = part.half,
            .shade = part.shade,
        };
    }
};
