//! Where the seats are, and the boxes they and the projector are made
//! of.
const std = @import("std");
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

/// Where a click finds a seat: a ball around its middle.
pub const seat_middle = 0.65;
pub const seat_reach = 0.38;

const seat_width = 0.62;
const row_depth = 1.05;
const aisle = 0.65;
/// Kept free around the projector and along the wall.
const middle_room = 1.7;
const wall_room = 1.3;

pub fn build(gpa: std.mem.Allocator, settings: Settings, seats: *std.ArrayList(Seat), blocks: *std.ArrayList(Block)) error{OutOfMemory}!void {
    seats.clearRetainingCapacity();
    blocks.clearRetainingCapacity();
    const most = settings.radius() - wall_room;
    switch (settings.seats) {
        .none => {},
        .rows => {
            // The front quarter is left to the presenter.
            var y = -0.55 * settings.radius();
            while (y <= most) : (y += row_depth) {
                var x: f64 = aisle + seat_width / 2.0;
                while (std.math.hypot(x, y) <= most) : (x += seat_width) {
                    if (std.math.hypot(x, y) < middle_room) continue;
                    try seats.append(gpa, .{ .x = -x, .y = y, .yaw = 0 });
                    try seats.append(gpa, .{ .x = x, .y = y, .yaw = 0 });
                }
            }
        },
        .rings => {
            var ring: f64 = middle_room + 0.8;
            while (ring <= most) : (ring += row_depth) {
                const around = 2 * std.math.pi * ring;
                const count: usize = @intFromFloat(around / seat_width);
                for (0..count) |i| {
                    const angle = (@as(f64, @floatFromInt(i)) + 0.5) / @as(f64, @floatFromInt(count)) * 2 * std.math.pi;
                    const x = ring * @cos(angle);
                    const y = ring * @sin(angle);
                    // Ways in from both sides.
                    if (@abs(y) < aisle) continue;
                    try seats.append(gpa, .{ .x = x, .y = y, .yaw = std.math.atan2(-x, y) });
                }
            }
        },
    }
    for (seats.items) |seat| {
        const floor = settings.slope() * seat.y;
        for (chair) |part| try blocks.append(gpa, part.at(seat, floor));
    }
    for (projector) |part| try blocks.append(gpa, part.at(.{ .x = 0, .y = 0, .yaw = part.turn }, 0));
}

const Part = struct {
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

const chair = [_]Part{
    .{ .height = 0.2, .half = .{ 0.2, 0.18, 0.2 }, .shade = 0.10 },
    .{ .height = 0.45, .half = .{ 0.24, 0.25, 0.06 }, .shade = 0.30 },
    .{ .back = 0.3, .height = 0.7, .half = .{ 0.24, 0.05, 0.26 }, .shade = 0.24 },
};

/// Two boxes a turn of 45 degrees apart look round enough.
const projector = [_]Part{
    .{ .height = 0.45, .half = .{ 0.5, 0.5, 0.45 }, .shade = 0.12 },
    .{ .height = 0.45, .half = .{ 0.5, 0.5, 0.45 }, .shade = 0.12, .turn = std.math.pi / 4.0 },
    .{ .height = 1.05, .half = .{ 0.24, 0.24, 0.2 }, .shade = 0.2 },
    .{ .height = 1.05, .half = .{ 0.24, 0.24, 0.2 }, .shade = 0.2, .turn = std.math.pi / 4.0 },
};
