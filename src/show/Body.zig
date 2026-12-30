//! The current state of a declared object, a body of the solar system, or the
//! observer.
const std = @import("std");
const act = @import("Action.zig");
const Model = @import("../model/Model.zig");
const Sky = @import("../sky/Sky.zig");
const Trail = @import("Trail.zig");
const vec = @import("../render/vec.zig");

const Body = @This();

pub const Prop = act.Prop;
pub const Values = std.EnumArray(Prop, [3]f64);

/// A model, or the frames of an animation; a missing frame is null.
pub const Shape = struct {
    frames: []const ?*const Model,
};

/// What the forward axis of a body follows once `end` is reached; until then
/// it turns there from `from`.
pub const Facing = struct {
    goal: union(enum) { body: u32, point: vec.Vec, attitude: [3]f64 },
    /// The heading to take; null keeps the current one.
    roll: ?act.Roll,
    from: [3]f64 = .{ 0, 0, 0 },
    start: f64 = 0,
    end: f64,
};

/// Brightness of the trails themselves, in percent. A guess.
const default_trails = 50;

pub const defaults: Values = blk: {
    var values: Values = .initFill(.{ 0, 0, 0 });
    values.set(.scale, .{ 1, 1, 1 });
    values.set(.brightness, .{ 100, 0, 0 });
    values.set(.trails, .{ default_trails, 0, 0 });
    break :blk values;
};

/// Lower case. Empty for the observer and for a free place.
name: []const u8,
/// The number of the show file that declared it, if only that file knows it.
owner: ?u32 = null,
values: Values = defaults,
shape: ?*const Shape = null,
draw_frame: ?act.Frame = null,
/// Brightness was set for this body, so that of the parent does not matter;
/// otherwise a member takes it from the parent. A guess: shows fade a parent
/// out and go on with members they then light.
own_brightness: bool = false,
facing: ?Facing = null,
/// Show time at which a spin was last set. An attitude given later ends the
/// spin; one given at the same time does not.
spun_at: f64 = -std.math.inf(f64),
/// The same for a drift and a place.
moved_at: f64 = -std.math.inf(f64),
/// Attitude at the start of a gradual relative turn.
turn_base: [3]f64 = .{ 0, 0, 0 },
blink: ?u8 = null,
/// The number of the shape being read for it.
pending_shape: ?u32 = null,
builtin: bool = false,
/// Set for a body of the solar system: the date moves it.
sky_body: ?Sky.Name = null,
/// Set for a star of the star table: it stands here and is not drawn.
fixed: ?vec.Vec = null,
rendering: act.Rendering = .off,
trail: ?Trail = null,
/// The body it went to with `goto object` and moves along with. Needed by
/// shows that go to the Earth, back away, and let the date run to see the
/// loops of the planets.
attached_to: ?u32 = null,
/// 3 is sharp, 0 the most defocused. Like brightness, this and the next two
/// come from the parent until set for the member: shows set them for groups
/// that have no picture of their own.
focus: ?u8 = null,
sharp: ?bool = null,
/// Times drawn per refresh.
passes: ?u8 = null,
/// The next `reset` leaves it alone.
saved: bool = false,
members: std.ArrayList(u32) = .empty,

/// Shows another shape from now on, whatever is still being read.
pub fn setShape(body: *Body, shape: ?*const Shape) void {
    body.shape = shape;
    body.pending_shape = null;
}
