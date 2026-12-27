//! An object that shows declare, a body of the solar system, or the
//! observer: what it is like at the moment.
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

/// What a body's forward axis follows, once `end` is reached; until
/// then it turns there from `from`.
pub const Facing = struct {
    goal: union(enum) { body: u32, point: vec.Vec, attitude: [3]f64 },
    /// The heading to take; null keeps the one it has.
    roll: ?act.Roll,
    from: [3]f64 = .{ 0, 0, 0 },
    start: f64 = 0,
    end: f64,
};

/// Of the trails' own brightness, in percent. A guess.
const usual_trails = 50;

pub const defaults: Values = blk: {
    var values: Values = .initFill(.{ 0, 0, 0 });
    values.set(.scale, .{ 1, 1, 1 });
    values.set(.brightness, .{ 100, 0, 0 });
    values.set(.trails, .{ usual_trails, 0, 0 });
    break :blk values;
};

/// Lower case. The observer has none, and neither has a place that is
/// free for the next object.
name: []const u8,
/// The show file that declared it, by its number, if only that file
/// knows it.
owner: ?u32 = null,
values: Values = defaults,
shape: ?*const Shape = null,
drawn: ?act.Frame = null,
/// Brightness was set for this body. Without that a member takes
/// its parent's; with it the parent's does not matter. A guess:
/// shows fade a parent out and go on with members they then light.
lit: bool = false,
facing: ?Facing = null,
/// Attitude at the start of a gradual relative turn.
turn_base: [3]f64 = .{ 0, 0, 0 },
blink: ?u8 = null,
/// The number of the shape that is being read for it.
awaited: ?u32 = null,
builtin: bool = false,
/// Of the solar system: the date moves it.
star: ?Sky.Name = null,
/// A star of the star table, which stands here and is not drawn.
fixed: ?vec.Vec = null,
rendering: act.Rendering = .off,
trail: ?Trail = null,
/// The body it went to with `goto object`, and moves along with.
/// Shows go to the Earth, back away and let the date run to see
/// the planets' loops, which needs this.
rides: ?u32 = null,
/// 3 is sharp, 0 the most defocused. As with the brightness, a member takes
/// this and the next two from its parent until they are set for it: shows
/// set them for groups that have no picture of their own.
focus: ?u8 = null,
sharp: ?bool = null,
/// Times drawn per refresh.
passes: ?u8 = null,
/// The next `reset` leaves it as it is.
saved: bool = false,
members: std.ArrayList(u32) = .empty,

/// Shows another shape from now on, whatever is still being read for it.
pub fn give(body: *Body, shape: ?*const Shape) void {
    body.shape = shape;
    body.awaited = null;
}
