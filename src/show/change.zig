//! Every change made to a stage from outside, by commands, dials, buttons,
//! and settings, as plain data. A second stage given the same changes at the
//! same times shows the same picture. Bodies go by index; texts and shapes
//! stay in place and are never overwritten.
const std = @import("std");
const act = @import("Action.zig");
const Body = @import("Body.zig");
const Sky = @import("../sky/Sky.zig");
const Stage = @import("Stage.zig");
const nudge = @import("dials/nudge.zig").nudge;
const vec = @import("../render/vec.zig");

pub const Change = union(enum) {
    /// Does nothing if the object exists. Only the show file `owner` knows it, if
    /// given.
    declare: struct { name: []const u8, owner: ?u32 = null },
    remove_owned: u32,
    /// The object was there from the start.
    builtin: u32,
    /// The object is this body of the solar system.
    star: struct { body: u32, which: Sky.Name },
    /// The object is a star of the star table.
    fixed: struct { body: u32, place: vec.Vec },

    shape: struct { body: u32, shape: ?*const Body.Shape },
    /// The shape comes later, under this number.
    awaited: struct { body: u32, number: u32 },
    /// Shares the shape of another body.
    ibid: struct { body: u32, other: u32 },
    initialize: struct { definitions: bool, memberships: bool },
    init_bodies,

    set: struct { body: u32, prop: act.Prop, value: [3]f64, relative: bool = false, until: ?f64 = null },
    /// Shifts a value on top of what a show does with it.
    nudge: struct { body: u32, prop: act.Prop, by: [3]f64 },
    tour: struct { body: u32, tour: u32, value: [3]f64, relative: bool, until: ?f64 },
    /// `tour` is 0 outside a tour, here and below.
    go: struct { body: u32, goal: u32, until: ?f64 = null, tour: u32 = 0 },
    slide: struct { body: u32, by: [3]f64, until: ?f64, tour: u32 },
    turn: struct { body: u32, by: [3]f64, until: ?f64 },
    stop: struct { body: u32, what: enum { motion, spin }, until: ?f64 },
    face: struct { body: u32, facing: Body.Facing },
    face_stop: u32,
    date_step: struct { days: f64, every: f64 },

    /// Null erases it.
    draw: struct { body: u32, frame: ?act.Frame },
    erase_all,
    rendering: struct { body: u32, rendering: act.Rendering },
    trail: struct { body: u32, on: bool },
    focus: struct { body: u32, level: @FieldType(Body, "focus") },
    sharp: struct { body: u32, on: @FieldType(Body, "sharp") },
    passes: struct { body: u32, count: @FieldType(Body, "passes") },
    blink: struct { body: u32, group: @FieldType(Body, "blink") },
    blink_group: struct { group: u8, blink: Stage.Blink },
    member_add: struct { parent: u32, child: u32 },
    member_remove: struct { parent: u32, child: u32 },
    member_none: u32,

    save: u32,
    reset: u32,
    reset_all,
    beam: bool,
    cover: @FieldType(@import("LensCover.zig"), "wanted"),
    house: bool,
    cove: @import("CoveLights.zig"),
    /// One flash, with a taper of so many seconds.
    strobe: f64,
    sky: Sky,
};

/// A change and the stage time it was made at.
pub const Timed = struct { time: f64, change: Change };

/// The changes of one stage, to be made to another.
pub const Record = struct {
    gpa: std.mem.Allocator,
    list: std.ArrayList(Timed) = .empty,
};

/// Makes a change now, and records it if there is a record.
pub fn change(stage: *Stage, what: Change) error{OutOfMemory}!void {
    if (stage.record) |record| try record.list.append(record.gpa, .{ .time = stage.now, .change = what });
    const bodies = stage.bodies.items;
    switch (what) {
        .declare => |it| _ = try stage.declareFor(it.name, it.owner),
        .remove_owned => |owner| stage.removeOwned(owner),
        .builtin => |body| bodies[body].builtin = true,
        .star => |it| {
            bodies[it.body].sky_body = it.which;
            bodies[it.body].values.set(.position, stage.sky.position(it.which, stage.date()));
        },
        .fixed => |it| {
            bodies[it.body].fixed = it.place;
            bodies[it.body].values.set(.position, it.place);
        },
        .shape => |it| bodies[it.body].setShape(it.shape),
        .awaited => |it| bodies[it.body].pending_shape = it.number,
        .ibid => |it| {
            bodies[it.body].shape = bodies[it.other].shape;
            bodies[it.body].pending_shape = bodies[it.other].pending_shape;
        },
        .initialize => |it| stage.initialize(it.definitions, it.memberships),
        .init_bodies => stage.initBodies(),
        .set => |it| try stage.set(it.body, it.prop, it.value, it.relative, it.until),
        .nudge => |it| nudge(stage, it.body, it.prop, it.by),
        .tour => |it| try stage.tourTo(it.body, it.tour, it.value, it.relative, it.until),
        .go => |it| try stage.goTo(it.body, it.goal, it.until, it.tour),
        .slide => |it| try stage.slide(it.body, it.by, it.until, it.tour),
        .turn => |it| try stage.turn(it.body, it.by, it.until),
        .stop => |it| try stage.stop(it.body, switch (it.what) {
            .motion => &.{ .position_rate, .slide_rate },
            .spin => &.{ .attitude_rate, .turn_rate },
        }, it.until),
        .face => |it| stage.face(it.body, it.facing),
        .face_stop => |body| bodies[body].facing = null,
        .date_step => |it| stage.date_step = .{ .days = it.days, .every = it.every, .next = stage.now + it.every },
        .draw => |it| bodies[it.body].draw_frame = it.frame,
        .erase_all => for (bodies) |*body| {
            body.draw_frame = null;
        },
        .rendering => |it| {
            bodies[it.body].rendering = it.rendering;
            bodies[it.body].draw_frame = if (it.rendering == .off) null else .stellar;
        },
        .trail => |it| bodies[it.body].trail = if (it.on) try .init(stage.arena) else null,
        .focus => |it| bodies[it.body].focus = it.level,
        .sharp => |it| bodies[it.body].sharp = it.on,
        .passes => |it| bodies[it.body].passes = it.count,
        .blink => |it| bodies[it.body].blink = it.group,
        .blink_group => |it| try stage.blinks.put(stage.arena, it.group, it.blink),
        .member_add => |it| try stage.addMember(it.parent, it.child),
        .member_remove => |it| stage.removeMember(it.parent, it.child),
        .member_none => |body| bodies[body].members.clearRetainingCapacity(),
        .save => |body| bodies[body].saved = true,
        .reset => |body| stage.resetBody(body),
        .reset_all => stage.resetAll(),
        .beam => |on| stage.beam_on = on,
        .cover => |wanted| stage.cover.wanted = wanted,
        .house => |on| stage.house = on,
        .cove => |lights| stage.cove = lights,
        .strobe => |taper| stage.strobe = .flash(taper),
        .sky => |sky| stage.setSky(sky),
    }
}
