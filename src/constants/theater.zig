//! The theater of the audience's view, for `../theater/`. Meters and degrees.
const std = @import("std");
const seating = @import("../theater/seating.zig");

const Part = seating.Part;

/// See `Settings` in `../theater/Theater.zig`.
pub const usual = struct {
    pub const diameter = 15;
    pub const tilt = 0;
    pub const rim = 2.4;
    pub const field = 180;
    /// Of the picture, the beam's thickness and its brightness, in percent.
    /// The Blender add-on has the last two too, in `settings.py`.
    pub const light = 100;
    pub const beam = 60;
    pub const brightness = 75;
    pub const seats: seating.Plan = .rows;
};
pub const least = struct {
    pub const diameter = 5;
    pub const tilt = 0;
    pub const rim = 0.5;
    pub const field = 120;
    /// Of the light and the beam's brightness.
    pub const percent = 10;
};
pub const most = struct {
    pub const diameter = 40;
    pub const tilt = 30;
    /// Of the diameter.
    pub const rim_share = 0.3;
    pub const field = 180;
    pub const percent = 400;
};

// The visitor.

pub const seated_eye = 1.2;
pub const standing_eye = 1.65;
/// Nearest the visitor gets to dome and floor.
pub const elbow_room = 0.4;
pub const walking_speed = 2.5;
pub const least_view = 15.0;
pub const widest_view = 110.0;
pub const steepest = 89.0;
/// The visitor takes the seat nearest to this: meters along x, and toward
/// the back as a part of the radius.
pub const first_place = struct {
    pub const x = -1;
    pub const back = 0.4;
};
/// Where the view is at first: up, and from its lower to its upper edge.
pub const first_pitch = 26;
pub const first_view = 88;
/// The view gets that much narrower with each step of the wheel.
pub const zoom_step = 0.95;

// The seats.

/// Where a click finds a seat: a ball around its middle.
pub const seat_middle = 0.65;
pub const seat_reach = 0.38;

pub const seat_width = 0.62;
pub const row_depth = 1.05;
pub const aisle = 0.65;
/// Kept free around the projector and along the wall.
pub const middle_room = 1.7;
pub const wall_room = 1.3;
/// The first row before the middle, as a part of the radius: the front quarter
/// is left to the presenter. The first ring, from the room in the middle.
pub const first_row = 0.55;
pub const first_ring = 0.8;

pub const chair = [_]Part{
    .{ .height = 0.2, .half = .{ 0.2, 0.18, 0.2 }, .shade = 0.10 },
    .{ .height = 0.45, .half = .{ 0.24, 0.25, 0.06 }, .shade = 0.30 },
    .{ .back = 0.3, .height = 0.7, .half = .{ 0.24, 0.05, 0.26 }, .shade = 0.24 },
};

/// Two boxes a turn of 45 degrees apart look round enough.
pub const projector = [_]Part{
    .{ .height = 0.45, .half = .{ 0.5, 0.5, 0.45 }, .shade = 0.12 },
    .{ .height = 0.45, .half = .{ 0.5, 0.5, 0.45 }, .shade = 0.12, .turn = std.math.pi / 4.0 },
    .{ .height = 1.05, .half = .{ 0.24, 0.24, 0.2 }, .shade = 0.2 },
    .{ .height = 1.05, .half = .{ 0.24, 0.24, 0.2 }, .shade = 0.2, .turn = std.math.pi / 4.0 },
};
