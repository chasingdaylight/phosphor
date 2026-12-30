//! The room under the dome and the visitor in it. In meters, from the middle
//! of the floor; z is up and -y the front, so the audience's right is -x.
const std = @import("std");
const sizes = @import("../constants/theater.zig");
const Block = @import("../gpu/shared.zig").Block;
const console_size = @import("../constants/console.zig");
const seating = @import("seating.zig");
const console = @import("console.zig");

const Theater = @This();

pub const Vec = [3]f64;

pub const Settings = @import("Settings.zig");

/// Where the visitor is and looks.
pub const Visitor = struct { eye: Vec, heading: f64, pitch: f64, view: f64 };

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
blocks_changed: bool = true,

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

pub fn visitor(theater: *const Theater) Visitor {
    return .{ .eye = theater.eye, .heading = theater.heading, .pitch = theater.pitch, .view = theater.view };
}

/// Moves the visitor to where another one in the same theater is.
pub fn setVisitor(theater: *Theater, other: Visitor) void {
    theater.eye = other.eye;
    theater.heading = other.heading;
    theater.pitch = other.pitch;
    theater.view = other.view;
}

/// Rebuilds the room. A seated visitor gets the new seat nearest to the old
/// place.
pub fn configure(theater: *Theater, gpa: std.mem.Allocator, settings: Settings) error{OutOfMemory}!void {
    const first = theater.blocks.items.len == 0;
    theater.settings = settings.clamped();
    try seating.build(gpa, theater.settings, &theater.seats, &theater.blocks);
    theater.blocks_changed = true;
    if (first) return theater.reset();
    if (theater.seat != null) {
        if (theater.nearest(theater.eye)) |index| return theater.sit(index);
    }
    theater.setEye(theater.eye);
}

/// Back to the first place and direction: at the desk of the operator, if there
/// is one.
pub fn reset(theater: *Theater) void {
    theater.heading = 0;
    theater.pitch = sizes.first_pitch;
    theater.view = sizes.first_view;
    theater.seat = null;
    if (theater.hasDesk()) {
        theater.sit(theater.seats.items.len - 1);
        theater.pitch = theater.pitchOverFrontRim();
        return;
    }
    if (theater.nearest(.{ sizes.first_place.x, sizes.first_place.back * theater.settings.radius(), 0 })) |index| return theater.sit(index);
    theater.setEye(.{ 0, 0, sizes.standing_eye });
}

/// Degrees up that put the front point of the springline `seat.below_rim`
/// above the lower edge of the view.
fn pitchOverFrontRim(theater: *const Theater) f64 {
    const tilt = std.math.degreesToRadians(theater.settings.tilt);
    const radius = theater.settings.radius();
    const ahead = theater.eye[1] + radius * @cos(tilt);
    const above = theater.settings.rim - radius * @sin(tilt) - theater.eye[2];
    const rim = std.math.radiansToDegrees(std.math.atan2(above, ahead));
    return @min(rim - console_size.seat.below_rim + theater.view / 2, sizes.steepest);
}

fn nearest(theater: *const Theater, to: Vec) ?usize {
    var best: ?usize = null;
    var best_distance: f64 = std.math.inf(f64);
    for (theater.seats.items, 0..) |seat, index| {
        const distance = std.math.hypot(seat.x - to[0], seat.y - to[1]);
        if (distance < best_distance) {
            best_distance = distance;
            best = index;
        }
    }
    return best;
}

/// Whether there is a desk for the operator.
pub fn hasDesk(theater: *const Theater) bool {
    return console.deskDistance(theater.settings) != null;
}

/// Whether the visitor is on the side of the desk where the round monitor shows
/// the preview of the dome.
pub fn seesPreview(theater: *const Theater) bool {
    const desk = console.deskDistance(theater.settings) orelse return false;
    return theater.eye[1] > desk;
}

pub fn floorAt(theater: *const Theater, y: f64) f64 {
    return theater.settings.slope() * y;
}

/// Sits down, facing the way the seat does.
pub fn sit(theater: *Theater, index: usize) void {
    const seat = theater.seats.items[index];
    theater.eye = .{ seat.x, seat.y, theater.floorAt(seat.y) + sizes.seated_eye };
    if (theater.seat != index) theater.heading = -std.math.radiansToDegrees(seat.yaw);
    theater.seat = index;
}

/// Leaves the seat for a point: x to the left, y to the back, and z up from
/// the middle of the floor, in meters.
pub fn stand(theater: *Theater, point: Vec) void {
    theater.seat = null;
    theater.setEye(point);
}

/// Puts the eye at a point. The dome and the wall stop it at its height over
/// the floor, and the dome also limits that height.
fn setEye(theater: *Theater, point: Vec) void {
    const rim = theater.settings.rim;
    const slope = theater.settings.slope();
    const max_radius = theater.settings.radius() - sizes.elbow_room;
    const height = @max(point[2] - theater.floorAt(point[1]), sizes.elbow_room);
    // The part of the way from the middle where it is still inside: a root of
    // `a * part * part + b * part + c`.
    const up = std.math.clamp(height - rim, -max_radius, max_radius);
    const lift = slope * point[1];
    const a = point[0] * point[0] + point[1] * point[1] + lift * lift;
    const b = 2 * lift * up;
    const c = up * up - max_radius * max_radius;
    const part = if (a + b + c <= 0) 1 else (@sqrt(b * b - 4 * a * c) - b) / (2 * a);
    theater.eye = .{ part * point[0], part * point[1], rim + up + part * lift };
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

/// Turns the view as if the picture were dragged, in fractions of its height.
pub fn look(theater: *Theater, right: f64, down: f64) void {
    theater.heading = @mod(theater.heading - right * theater.view + 180, 360) - 180;
    theater.pitch = std.math.clamp(theater.pitch + down * theater.view, -sizes.steepest, sizes.steepest);
}

pub fn zoom(theater: *Theater, steps: f64) void {
    theater.view = std.math.clamp(theater.view * std.math.pow(f64, sizes.zoom_step, steps), sizes.least_view, sizes.widest_view);
}

/// Walks for some seconds; ahead, right, and up are -1 to 1.
pub fn walk(theater: *Theater, seconds: f64, ahead: f64, right: f64, up: f64) void {
    if (ahead == 0 and right == 0 and up == 0) return;
    theater.seat = null;
    const h = std.math.degreesToRadians(theater.heading);
    const step = sizes.walking_speed * seconds;
    const dy = -ahead * @cos(h) + right * @sin(h);
    // Along the floor.
    theater.moveBy(.{ step * (-ahead * @sin(h) - right * @cos(h)), step * dy, step * dy * theater.settings.slope() });
    theater.moveVertically(step * up);
}

/// Goes straight on, and stops at the wall or the dome.
fn moveBy(theater: *Theater, by: Vec) void {
    const max_radius = theater.settings.radius() - sizes.elbow_room;
    const from: Vec = .{ theater.eye[0], theater.eye[1], theater.eye[2] - theater.settings.rim };
    // The part of the way that is inside: a root of `a * part * part + b * part
    // + c`.
    var a: f64 = 0;
    var b: f64 = 0;
    var c = -max_radius * max_radius;
    for (from, by) |f, d| {
        a += d * d;
        b += 2 * f * d;
        c += f * f;
    }
    const part = if (a + b + c <= 0) 1 else std.math.clamp((@sqrt(@max(b * b - 4 * a * c, 0)) - b) / (2 * a), 0, 1);
    for (&theater.eye, by) |*eye, d| eye.* += part * d;
}

/// Straight up or down, as far as there is room.
fn moveVertically(theater: *Theater, by: f64) void {
    const x, const y, const z = theater.eye;
    const rim = theater.settings.rim;
    const max_radius = theater.settings.radius() - sizes.elbow_room;
    const room = @sqrt(@max(max_radius * max_radius - x * x - y * y, 0));
    const lowest = @max(theater.floorAt(y) + sizes.elbow_room, rim - room);
    theater.eye[2] = @max(@min(z + by, rim + room), lowest);
}

/// The direction of a point in the picture: `x` and `y` are -1 to 1, to the
/// right and up.
fn ray(theater: *const Theater, x: f64, y: f64, aspect: f64) Vec {
    const to = theater.axes();
    const half = @tan(std.math.degreesToRadians(theater.view / 2));
    var direction: Vec = undefined;
    for (&direction, to.ahead, to.right, to.up) |*slot, a, r, u| slot.* = a + x * half * aspect * r + y * half * u;
    return direction;
}

/// Goes to the clicked seat or place on the floor. False if it was neither.
pub fn click(theater: *Theater, x: f64, y: f64, aspect: f64) bool {
    const direction = theater.ray(x, y, aspect);
    const length = @sqrt(direction[0] * direction[0] + direction[1] * direction[1] + direction[2] * direction[2]);
    var nearest_along: f64 = std.math.inf(f64);
    var found: ?usize = null;
    for (theater.seats.items, 0..) |seat, index| {
        if (theater.seat == index) continue;
        const middle: Vec = .{ seat.x, seat.y, theater.floorAt(seat.y) + sizes.seat_middle };
        var along: f64 = 0;
        var square: f64 = 0;
        for (middle, theater.eye, direction) |m, e, d| {
            along += (m - e) * d / length;
            square += (m - e) * (m - e);
        }
        if (along <= 0 or along >= nearest_along or square - along * along > sizes.seat_reach * sizes.seat_reach) continue;
        nearest_along = along;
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
    theater.setEye(.{ spot[0], spot[1], theater.floorAt(spot[1]) + sizes.standing_eye });
    return true;
}
