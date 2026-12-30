//! The theater that the theater view shows, for `../theater/`. Meters and degrees.
const seating = @import("../theater/seating.zig");
const BackPart = @import("../theater/BackPart.zig");
const Part = @import("../theater/Part.zig");
const Rate = @import("../show/frame_rate.zig").Rate;

/// See `../theater/Settings.zig`. The dome is 50 feet wide, as in Dayton. The
/// rim is as high over the lens as the guide of the Digistar II says: 10
/// degrees, seen from the lens.
pub const usual = struct {
    pub const diameter = 15.24;
    pub const tilt = 0;
    pub const rim = 2.6;
    pub const field = 180;
    /// Percent: light of the picture.
    pub const light = 100;
    /// Light of the room with the house lights off and on, as on a fader: 0 is
    /// pitch black, and 100 fully lit.
    pub const dark = 40;
    pub const bright = 100;
    /// Percent: how much light the seats throw back.
    pub const reflectivity = 100;
    /// Color of the cove lights, as on the screen of a computer: sky blue.
    pub const cove_red = 135;
    pub const cove_green = 206;
    pub const cove_blue = 235;
    /// Seconds in which the flash of the strobe fades to dark.
    pub const taper = 0.35;
    /// Percent: how green the beam is, from `white` to `green` in `beam.zig`.
    pub const saturation = 50;
    /// Percent: thickness of the beam, and its brightness. The Blender add-on
    /// asks for them with `phosphor facts`.
    pub const beam = 100;
    pub const brightness = 60;
    pub const seats: seating.Plan = .rows;
    /// Pictures per second until a show sets another rate: one every 20 ms, the
    /// nominal time by the Quick Reference Guide of the Digistar II, page 29.
    pub const render_fps = 50;
    /// Frames per second to expect from the time code that a show follows.
    pub const sync_fps: Rate = .render;
    pub const sync_dropframe = true;
};
pub const least = struct {
    pub const diameter = 5;
    pub const tilt = 0;
    pub const rim = 0.5;
    pub const field = 120;
    pub const render_fps = 10;
    /// For the light and the beam brightness.
    pub const percent = 10;
};
pub const most = struct {
    pub const diameter = 40;
    pub const tilt = 30;
    /// Of the diameter.
    pub const rim_share = 0.3;
    pub const field = 180;
    pub const percent = 400;
    /// For the beam saturation and the light of the room.
    pub const share = 100;
    pub const taper = 10;
    pub const render_fps = 120;
    /// For each part of a color.
    pub const color = 255;
};

// The visitor.

pub const seated_eye = 1.2;
pub const standing_eye = 1.65;
/// Nearest the visitor gets to the dome and the floor.
pub const elbow_room = 0.4;
pub const walking_speed = 2.5;
pub const least_view = 15.0;
pub const widest_view = 110.0;
pub const steepest = 89.0;
/// The visitor takes the seat nearest to this: meters along x, and toward the
/// back as a part of the radius.
pub const first_place = struct {
    pub const x = -1;
    pub const back = 0.4;
};
/// The first view: how far up, and from its lower to its upper edge.
pub const first_pitch = 26;
pub const first_view = 88;
/// Each step of the wheel narrows the view by this factor.
pub const zoom_step = 0.95;
/// Steps a second while a zoom key is held.
pub const zoom_key_rate = 20;
/// A camera that goes around a point; see `../theater/Orbit.zig`.
pub const orbit = struct {
    /// Degrees that a drag as long as the picture is high turns it.
    pub const turn = 180.0;
    /// Nearest it gets to its point.
    pub const nearest = 0.05;
};

// The seats.

/// Where a click finds a seat: a ball around its middle.
pub const seat_middle = 0.65;
pub const seat_reach = 0.38;

/// With these and the usual dome, the rows have 174 seats, as in Dayton.
pub const seat_width = 0.56;
pub const row_depth = 0.92;
/// On both sides of the pit.
pub const aisle = 1.0;
/// In each row of the middle section, which is about as wide as the pit.
pub const middle_seats = 6;
/// From the walls of the pit to the middle of the seats in front and behind.
pub const before_pit = 0.5;
pub const behind_pit = 0.8;
/// Kept free along the wall.
pub const wall_room = 0.95;
/// The first row before the middle, as a part of the radius: the front is left
/// to the presenter.
pub const first_row = 0.68;
/// The first ring, from the middle, and half of the aisles through the rings.
pub const middle_room = 2.3;
pub const first_ring = 0.5;
pub const ring_aisle = 0.65;

/// A seat of the audience; `../theater/chair.zig` makes its boxes.
pub const chair = struct {
    /// Blue, as the seats in Dayton were at the time of the Digistar II. The
    /// shape is that of the newer ones, which the photos show better.
    pub const blue = [3]f32{ 0.45, 0.7, 1.3 };
    const wood = [3]f32{ 1.3, 0.6, 0.4 };
    /// From upright, in radians: 40 degrees, for looking up at the dome.
    pub const recline = 0.7;
    /// Where the back of the seat begins: toward the back, and up.
    pub const hinge = [2]f64{ 0.2, 0.4 };

    pub const base = [_]Part{
        // The foot and the post.
        .{ .height = 0.01, .half = .{ 0.05, 0.16, 0.01 }, .shade = 0.2 },
        .{ .height = 0.18, .half = .{ 0.03, 0.05, 0.17 }, .shade = 0.10 },
        // The shell and the cushion.
        .{ .height = 0.37, .half = .{ 0.225, 0.22, 0.03 }, .lean = -0.08, .shade = 0.12, .tint = blue },
        .{ .back = -0.01, .height = 0.44, .half = .{ 0.215, 0.23, 0.045 }, .lean = -0.08, .shade = 0.28, .tint = blue },
    };

    /// The shell of the back, its cushion, and the headrest.
    pub const back = [_]BackPart{
        .{ .along = 0.38, .out = 0, .half = .{ 0.235, 0.02, 0.4 }, .shade = 0.14 },
        .{ .along = 0.27, .out = 0.05, .half = .{ 0.215, 0.03, 0.25 }, .shade = 0.26 },
        .{ .along = 0.655, .out = 0.05, .half = .{ 0.215, 0.04, 0.12 }, .shade = 0.36 },
    };

    /// The armrests and their supports. Neighbors share them.
    pub const sides = [_]Part{
        .{ .side = -seat_width / 2.0, .back = 0.02, .height = 0.62, .half = .{ 0.03, 0.2, 0.015 }, .shade = 0.3, .tint = wood },
        .{ .side = seat_width / 2.0, .back = 0.02, .height = 0.62, .half = .{ 0.03, 0.2, 0.015 }, .shade = 0.3, .tint = wood },
        .{ .side = -seat_width / 2.0, .back = 0.08, .height = 0.44, .half = .{ 0.022, 0.12, 0.165 }, .shade = 0.12, .tint = blue },
        .{ .side = seat_width / 2.0, .back = 0.08, .height = 0.44, .half = .{ 0.022, 0.12, 0.165 }, .shade = 0.12, .tint = blue },
    };
};
