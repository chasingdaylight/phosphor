//! Where the seats are, and the boxes that form them and the other furniture.
const std = @import("std");
const sizes = @import("../constants/theater.zig");
const pit_size = @import("../constants/pit.zig");
const console_size = @import("../constants/console.zig");
const projector = @import("projector.zig");
const pit = @import("pit.zig");
const console = @import("console.zig");
const chair = @import("chair.zig");
const mouse = @import("mouse.zig");
const Part = @import("Part.zig");
const Block = @import("../gpu/shared.zig").Block;
const Settings = @import("Settings.zig");

pub const Plan = enum {
    /// All facing the front, in three sections with an aisle on each side of
    /// the pit.
    rows,
    /// Circles that face the projector.
    rings,
    none,
};

pub const Seat = Part.Place;

/// Where there is a desk for the operator, the last seat is the one there.
pub fn build(gpa: std.mem.Allocator, settings: Settings, seats: *std.ArrayList(Seat), blocks: *std.ArrayList(Block)) error{OutOfMemory}!void {
    seats.clearRetainingCapacity();
    blocks.clearRetainingCapacity();
    const most = settings.radius() - sizes.wall_room;
    switch (settings.seats) {
        .none => {},
        .rows => {
            // The front is left to the presenter.
            var y = -sizes.first_row * settings.radius();
            while (y <= most) : (y += sizes.row_depth) {
                if (middleRow(settings, y, most)) {
                    for (0..sizes.middle_seats) |i| {
                        const x = (@as(f64, @floatFromInt(i)) - (sizes.middle_seats - 1.0) / 2.0) * sizes.seat_width;
                        try seats.append(gpa, .{ .x = x, .y = y });
                    }
                }
                var x: f64 = pit_size.outer_half_width + sizes.aisle + sizes.seat_width / 2.0;
                while (std.math.hypot(x, y) <= most) : (x += sizes.seat_width) {
                    try seats.append(gpa, .{ .x = -x, .y = y });
                    try seats.append(gpa, .{ .x = x, .y = y });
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
                    // Aisles from both sides.
                    if (@abs(y) < sizes.ring_aisle) continue;
                    try seats.append(gpa, .{ .x = x, .y = y, .yaw = std.math.atan2(-x, y) });
                }
            }
        },
    }
    for (seats.items) |seat| {
        const floor = settings.slope() * seat.y;
        for (chair.parts) |part| {
            var block = part.at(seat, floor);
            for (&block.tint) |*color| color.* *= @floatCast(settings.reflectivity / 100);
            try blocks.append(gpa, block);
        }
    }
    for (pit.parts) |part| try blocks.append(gpa, part.at(.{}, 0));
    for (projector.parts) |part| try blocks.append(gpa, part.at(.{}, 0));
    const desk = console.away(settings);
    if (desk) |y| {
        for (console.parts) |part| try blocks.append(gpa, part.at(.{ .y = y }, settings.slope() * y));
        try seats.append(gpa, .{ .x = 0, .y = y + console_size.seat.back });
    }
    const special = try blocks.addManyAsArray(gpa, last.count);
    for (pit.carpets, special[last.carpet..][0..last.carpets]) |part, *block| block.* = part.at(.{}, 0);
    // The rim of the pit is level; the walls reach down to the floor.
    const drop: f32 = @floatCast(settings.slope() * pit_size.outer_half_depth / 2);
    for (special[last.carpet..][0..pit.floor]) |*wall| {
        wall.center[2] -= drop;
        wall.half[2] += drop;
    }
    const lean: f32 = @floatCast(std.math.degreesToRadians(settings.tilt));
    special[last.carpet + pit.floor].lean = -lean;
    special[last.carpet + pit.floor].half[1] /= @cos(lean);
    // Without a desk, these are not drawn.
    const on_desk: Part.Place = .{ .y = desk orelse 0 };
    special[last.preview] = console.preview_front.at(on_desk, settings.slope() * on_desk.y);
    special[last.mouse] = mouse.body.at(on_desk, settings.slope() * on_desk.y);
    special[last.mark] = projector.marked_door.at(.{}, 0);
    special[last.lens] = projector.lens.at(.{}, 0);
}

/// The last blocks have shaders of their own; their order.
pub const last = struct {
    pub const count: u32 = 4 + carpets;
    pub const preview = 0;
    pub const mark = 1;
    pub const lens = 2;
    pub const mouse = 3;
    /// The first of them.
    pub const carpet = 4;
    pub const carpets: u32 = pit.carpets.len;
};

/// Whether the middle section has a row here: not at the pit or the desk of
/// the operator.
fn middleRow(settings: Settings, y: f64, most: f64) bool {
    if (std.math.hypot((sizes.middle_seats - 1.0) / 2.0 * sizes.seat_width, y) > most) return false;
    if (y > -pit_size.outer_half_depth - sizes.before_pit and y < pit_size.outer_half_depth + sizes.behind_pit) return false;
    return if (console.away(settings)) |desk| y < desk - console_size.passage else true;
}
