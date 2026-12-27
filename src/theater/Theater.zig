//! The room under the dome and the visitor in it. Meters; the origin
//! is the middle of the floor, z is up and -y the front, so that the
//! audience's right is -x.
const std = @import("std");
const display = @import("../constants/display.zig");
const sizes = @import("../constants/theater.zig");
const Block = @import("../gpu/shared.zig").Block;
const seating = @import("seating.zig");

const Theater = @This();

pub const Vec = [3]f64;

pub const Settings = struct {
    diameter: f64 = sizes.usual.diameter,
    /// Degrees the dome and the floor lean to the front.
    tilt: f64 = sizes.usual.tilt,
    /// Height of the dome's rim over the middle of the floor.
    rim: f64 = sizes.usual.rim,
    /// Degrees of sky the dome shows.
    field: f64 = sizes.usual.field,
    /// Percent.
    light: f64 = sizes.usual.light,
    /// Thickness of the projector's beam in percent.
    beam: f64 = sizes.usual.beam,
    /// Its brightness in percent.
    brightness: f64 = sizes.usual.brightness,
    seats: seating.Plan = sizes.usual.seats,

    pub fn radius(settings: Settings) f64 {
        return settings.diameter / 2;
    }

    /// The beam's thickness, 1 being `display.sharp_sigma`.
    pub fn beamWidth(settings: Settings) f32 {
        return @floatCast(settings.beam / 100);
    }

    pub fn beamBrightness(settings: Settings) f32 {
        return @floatCast(settings.brightness / 100);
    }

    /// Rise of the floor per meter toward the back.
    pub fn slope(settings: Settings) f64 {
        return @tan(std.math.degreesToRadians(settings.tilt));
    }

    fn within(settings: Settings) Settings {
        var kept = settings;
        kept.diameter = std.math.clamp(settings.diameter, sizes.least.diameter, sizes.most.diameter);
        kept.tilt = std.math.clamp(settings.tilt, sizes.least.tilt, sizes.most.tilt);
        kept.rim = std.math.clamp(settings.rim, sizes.least.rim, kept.diameter * sizes.most.rim_share);
        kept.field = std.math.clamp(settings.field, sizes.least.field, sizes.most.field);
        kept.light = std.math.clamp(settings.light, sizes.least.percent, sizes.most.percent);
        kept.beam = std.math.clamp(settings.beam, 100 * display.least_width, 100 * display.most_width);
        kept.brightness = std.math.clamp(settings.brightness, sizes.least.percent, sizes.most.percent);
        return kept;
    }
};

settings: Settings = .{},
seats: std.ArrayList(seating.Seat) = .empty,
blocks: std.ArrayList(Block) = .empty,
/// The visitor.
eye: Vec = .{ 0, 0, sizes.standing_eye },
/// Degrees to the right of the front, and up.
heading: f64 = 0,
pitch: f64 = sizes.first_pitch,
/// Vertical field of view in degrees.
view: f64 = sizes.first_view,
seat: ?usize = null,
/// The blocks changed since the renderer last took them.
rebuilt: bool = true,

pub fn init(gpa: std.mem.Allocator, settings: Settings) error{OutOfMemory}!Theater {
    var theater: Theater = .{};
    errdefer theater.deinit(gpa);
    try theater.configure(gpa, settings);
    return theater;
}

pub fn deinit(theater: *Theater, gpa: std.mem.Allocator) void {
    theater.seats.deinit(gpa);
    theater.blocks.deinit(gpa);
}

/// Rebuilds the room. Who sits stays as near to the old place as the
/// new seats allow.
pub fn configure(theater: *Theater, gpa: std.mem.Allocator, settings: Settings) error{OutOfMemory}!void {
    const first = theater.blocks.items.len == 0;
    theater.settings = settings.within();
    try seating.build(gpa, theater.settings, &theater.seats, &theater.blocks);
    theater.rebuilt = true;
    if (first) return theater.reset();
    if (theater.seat != null) {
        if (theater.nearest(theater.eye)) |index| return theater.sit(index);
    }
    theater.place(theater.eye);
}

/// Back to the first place, looking as at first.
pub fn reset(theater: *Theater) void {
    theater.heading = 0;
    theater.pitch = sizes.first_pitch;
    theater.view = sizes.first_view;
    theater.seat = null;
    if (theater.nearest(.{ sizes.first_place.x, sizes.first_place.back * theater.settings.radius(), 0 })) |index| return theater.sit(index);
    theater.place(.{ 0, 0, sizes.standing_eye });
}

fn nearest(theater: *const Theater, to: Vec) ?usize {
    var best: ?usize = null;
    var least: f64 = std.math.inf(f64);
    for (theater.seats.items, 0..) |seat, index| {
        const away = std.math.hypot(seat.x - to[0], seat.y - to[1]);
        if (away < least) {
            least = away;
            best = index;
        }
    }
    return best;
}

pub fn floorAt(theater: *const Theater, y: f64) f64 {
    return theater.settings.slope() * y;
}

/// Sits down, facing as the seat does.
pub fn sit(theater: *Theater, index: usize) void {
    const seat = theater.seats.items[index];
    theater.eye = .{ seat.x, seat.y, theater.floorAt(seat.y) + sizes.seated_eye };
    if (theater.seat != index) theater.heading = -std.math.radiansToDegrees(seat.yaw);
    theater.seat = index;
}

/// Puts the eye at a point, or the nearest one inside the room.
fn place(theater: *Theater, point: Vec) void {
    const rim = theater.settings.rim;
    const most = theater.settings.radius() - sizes.elbow_room;
    var eye = point;
    eye[2] = @max(eye[2], theater.floorAt(eye[1]) + sizes.elbow_room);
    const up = eye[2] - rim;
    const away = @sqrt(eye[0] * eye[0] + eye[1] * eye[1] + up * up);
    if (away > most) eye = .{ eye[0] * most / away, eye[1] * most / away, rim + up * most / away };
    theater.eye = eye;
}

pub const Axes = struct { ahead: Vec, right: Vec, up: Vec };

pub fn axes(theater: *const Theater) Axes {
    const h = std.math.degreesToRadians(theater.heading);
    const p = std.math.degreesToRadians(theater.pitch);
    return .{
        .ahead = .{ -@sin(h) * @cos(p), -@cos(h) * @cos(p), @sin(p) },
        .right = .{ -@cos(h), @sin(h), 0 },
        .up = .{ @sin(h) * @sin(p), @cos(h) * @sin(p), @cos(p) },
    };
}

/// Turns the view as if the picture were dragged, by parts of its
/// height.
pub fn look(theater: *Theater, right: f64, down: f64) void {
    theater.heading = @mod(theater.heading - right * theater.view + 180, 360) - 180;
    theater.pitch = std.math.clamp(theater.pitch + down * theater.view, -sizes.steepest, sizes.steepest);
}

pub fn zoom(theater: *Theater, steps: f64) void {
    theater.view = std.math.clamp(theater.view * std.math.pow(f64, sizes.zoom_step, steps), sizes.least_view, sizes.widest_view);
}

/// Walks for some seconds: ahead, right and up are -1 to 1.
pub fn walk(theater: *Theater, seconds: f64, ahead: f64, right: f64, up: f64) void {
    if (ahead == 0 and right == 0 and up == 0) return;
    theater.seat = null;
    const h = std.math.degreesToRadians(theater.heading);
    const step = sizes.walking_speed * seconds;
    const dy = -ahead * @cos(h) + right * @sin(h);
    var to = theater.eye;
    to[0] += step * (-ahead * @sin(h) - right * @cos(h));
    to[1] += step * dy;
    // Along the floor.
    to[2] += step * (up + dy * theater.settings.slope());
    theater.place(to);
}

/// The direction of a point of the picture: `x` and `y` are -1 to 1,
/// to the right and up.
fn ray(theater: *const Theater, x: f64, y: f64, aspect: f64) Vec {
    const to = theater.axes();
    const half = @tan(std.math.degreesToRadians(theater.view / 2));
    var direction: Vec = undefined;
    for (&direction, to.ahead, to.right, to.up) |*slot, a, r, u| slot.* = a + x * half * aspect * r + y * half * u;
    return direction;
}

/// Goes to what was clicked: a seat, or a place on the floor. False if
/// it was neither.
pub fn click(theater: *Theater, x: f64, y: f64, aspect: f64) bool {
    const direction = theater.ray(x, y, aspect);
    const size = @sqrt(direction[0] * direction[0] + direction[1] * direction[1] + direction[2] * direction[2]);
    var least: f64 = std.math.inf(f64);
    var found: ?usize = null;
    for (theater.seats.items, 0..) |seat, index| {
        if (theater.seat == index) continue;
        const middle: Vec = .{ seat.x, seat.y, theater.floorAt(seat.y) + sizes.seat_middle };
        var along: f64 = 0;
        var square: f64 = 0;
        for (middle, theater.eye, direction) |m, e, d| {
            along += (m - e) * d / size;
            square += (m - e) * (m - e);
        }
        if (along <= 0 or along >= least or square - along * along > sizes.seat_reach * sizes.seat_reach) continue;
        least = along;
        found = index;
    }
    if (found) |index| {
        theater.sit(index);
        return true;
    }
    const slope = theater.settings.slope();
    const falling = direction[2] - slope * direction[1];
    if (falling >= 0) return false;
    const t = (slope * theater.eye[1] - theater.eye[2]) / falling;
    const spot: Vec = .{ theater.eye[0] + t * direction[0], theater.eye[1] + t * direction[1], 0 };
    if (std.math.hypot(spot[0], spot[1]) > theater.settings.radius()) return false;
    theater.seat = null;
    theater.place(.{ spot[0], spot[1], theater.floorAt(spot[1]) + sizes.standing_eye });
    return true;
}
