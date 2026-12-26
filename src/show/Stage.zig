//! The state a show acts on: the observer, the declared objects and
//! the gradual changes in progress. Times are seconds of one clock.
const std = @import("std");
const Model = @import("../model/Model.zig");
const act = @import("Action.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const orient = @import("attitude.zig");
const Sky = @import("../sky/Sky.zig");
const Trail = @import("Trail.zig");

const Stage = @This();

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
    roll: ?f64,
    from: [3]f64 = .{ 0, 0, 0 },
    start: f64 = 0,
    end: f64,
};

/// Seconds: lit for `on` of every `period`.
pub const Blink = struct { period: f64, on: f64, offset: f64 };

pub const Body = struct {
    /// Lower case.
    name: []const u8,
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
    builtin: bool = false,
    /// Of the solar system: the date moves it.
    star: ?Sky.Name = null,
    rendering: act.Rendering = .off,
    trail: ?Trail = null,
    /// The body it went to with `goto object`, and moves along with.
    /// Shows go to the Earth, back away and let the date run to see
    /// the planets' loops, which needs this.
    rides: ?u32 = null,
    /// 3 is sharp, 0 the most defocused.
    focus: u8 = 3,
    sharp: bool = false,
    /// Times drawn per refresh.
    passes: u8 = 1,
    members: std.ArrayList(u32) = .empty,
};

pub const Tween = struct {
    body: u32,
    prop: Prop,
    from: [3]f64,
    to: [3]f64,
    start: f64,
    end: f64,
};

pub const defaults: Values = blk: {
    var values: Values = .initFill(.{ 0, 0, 0 });
    values.set(.scale, .{ 1, 1, 1 });
    values.set(.brightness, .{ 100, 0, 0 });
    break :blk values;
};

/// J2000.0.
pub const default_date = 2451545.0;
pub const observer = 0;

arena: std.mem.Allocator,
bodies: std.ArrayList(Body) = .empty,
tweens: std.ArrayList(Tween) = .empty,
blinks: std.AutoHashMapUnmanaged(u8, Blink) = .empty,
sky: Sky = .{},
/// The date the solar system stands at; null if some body is new.
sky_date: ?f64 = null,
now: f64 = 0,

pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!Stage {
    var stage: Stage = .{ .arena = arena };
    try stage.bodies.append(arena, .{ .name = "" });
    stage.resetBody(observer);
    return stage;
}

pub fn find(stage: *const Stage, name: []const u8) ?u32 {
    for (stage.bodies.items[1..], 1..) |body, index| {
        if (std.ascii.eqlIgnoreCase(body.name, name)) return @intCast(index);
    }
    return null;
}

/// The object of that name, made if it does not exist.
pub fn declare(stage: *Stage, name: []const u8) error{OutOfMemory}!u32 {
    if (stage.find(name)) |index| return index;
    const lower = try std.ascii.allocLowerString(stage.arena, name);
    try stage.bodies.append(stage.arena, .{ .name = lower });
    return @intCast(stage.bodies.items.len - 1);
}

fn dropTweens(stage: *Stage, body: u32, prop: ?Prop) void {
    var i: usize = 0;
    while (i < stage.tweens.items.len) {
        const tween = stage.tweens.items[i];
        if (tween.body == body and (prop == null or tween.prop == prop.?)) {
            _ = stage.tweens.swapRemove(i);
        } else i += 1;
    }
}

/// Sets a value now, or moves it there by `until`. With `chain`, a
/// change still in progress is kept and this one follows it (tours).
pub fn set(stage: *Stage, body: u32, prop: Prop, value: [3]f64, relative: bool, until: ?f64, chain: bool) error{OutOfMemory}!void {
    const item = &stage.bodies.items[body];
    switch (prop) {
        .brightness => if (body != observer and !item.lit) {
            item.values.set(.brightness, .{ stage.brightness(body, 0), 0, 0 });
            item.lit = true;
        },
        .position => if (!relative) {
            item.rides = null;
        },
        .attitude => {
            item.facing = null;
            stage.dropTweens(body, .turn);
        },
        // One kind of spin, or of drift, replaces the other.
        .attitude_rate => stage.halt(body, .turn_rate),
        .turn_rate => stage.halt(body, .attitude_rate),
        .position_rate => stage.halt(body, .slide_rate),
        .slide_rate => stage.halt(body, .position_rate),
        else => {},
    }
    var from = item.values.get(prop);
    var start = stage.now;
    if (chain) {
        for (stage.tweens.items) |tween| {
            if (tween.body == body and tween.prop == prop and tween.end >= start) {
                start = tween.end;
                from = tween.to;
            }
        }
    } else stage.dropTweens(body, prop);
    var to = value;
    if (relative) {
        for (&to, from) |*slot, base| slot.* += base;
    }
    const end = until orelse stage.now;
    if (end <= stage.now) {
        stage.bodies.items[body].values.set(prop, to);
        return;
    }
    try stage.tweens.append(stage.arena, .{ .body = body, .prop = prop, .from = from, .to = to, .start = @min(start, end), .end = end });
}

fn halt(stage: *Stage, body: u32, prop: Prop) void {
    stage.dropTweens(body, prop);
    stage.bodies.items[body].values.set(prop, .{ 0, 0, 0 });
}

/// Percent; a body without a brightness of its own has that of the
/// first body it is a member of.
fn brightness(stage: *const Stage, index: u32, depth: usize) f64 {
    const body = &stage.bodies.items[index];
    if (!body.lit and depth < 12) {
        for (stage.bodies.items[1..], 1..) |*parent, at| {
            if (std.mem.findScalar(u32, parent.members.items, index) != null) return stage.brightness(@intCast(at), depth + 1);
        }
    }
    return body.values.get(.brightness)[0];
}

/// Turns a body about its own axes, by `until` if given.
pub fn turn(stage: *Stage, index: u32, by: [3]f64, until: ?f64) error{OutOfMemory}!void {
    const body = &stage.bodies.items[index];
    const base = body.values.get(.attitude);
    if (until == null or until.? <= stage.now) return stage.set(index, .attitude, orient.turned(base, by), false, null, false);
    stage.dropTweens(index, .attitude);
    body.facing = null;
    body.turn_base = base;
    body.values.set(.turn, .{ 0, 0, 0 });
    try stage.set(index, .turn, by, false, until, false);
}

/// Moves a body along its own axes, by `until` if given.
pub fn slide(stage: *Stage, index: u32, by: [3]f64, until: ?f64) error{OutOfMemory}!void {
    const attitude = stage.bodies.items[index].values.get(.attitude);
    try stage.set(index, .position, mat.apply(orient.toMatrix(attitude), by), true, until, false);
}

/// Ends the motions of `props`, slowing down by `until` if given.
pub fn stop(stage: *Stage, index: u32, props: []const Prop, until: ?f64) error{OutOfMemory}!void {
    for (props) |prop| {
        const speed = stage.bodies.items[index].values.get(prop);
        stage.dropTweens(index, prop);
        // Only the motion in use: setting one kind ends the other.
        if (vec.length(speed) > 0) try stage.set(index, prop, .{ 0, 0, 0 }, false, until, false);
    }
}

/// Keeps a body facing something, from `facing.end` on.
pub fn face(stage: *Stage, index: u32, facing: Facing) void {
    const body = &stage.bodies.items[index];
    stage.dropTweens(index, .attitude);
    stage.dropTweens(index, .turn);
    body.facing = facing;
    body.facing.?.from = body.values.get(.attitude);
    body.facing.?.start = stage.now;
    stage.follow(body);
}

fn follow(stage: *const Stage, body: *Body) void {
    const facing = body.facing orelse return;
    const now = body.values.get(.attitude);
    const goal: [3]f64 = switch (facing.goal) {
        .attitude => |angles| angles,
        .point, .body => blk: {
            const point = switch (facing.goal) {
                .point => |point| point,
                // What stands in dome space sees the observer at its origin.
                .body => |other| if (other == observer and body.drawn == .obstinate)
                    vec.Vec{ 0, 0, 0 }
                else
                    stage.bodies.items[other].values.get(.position),
                .attitude => unreachable,
            };
            const way = orient.toward(vec.sub(point, body.values.get(.position))) orelse return;
            break :blk .{ way[0], way[1], facing.roll orelse now[2] };
        },
    };
    const span = facing.end - facing.start;
    const t = if (span <= 0) 1 else (stage.now - facing.start) / span;
    body.values.set(.attitude, orient.blend(facing.from, goal, t));
    if (t >= 1 and facing.goal == .attitude) body.facing = null;
}

pub fn blinkedOff(stage: *const Stage, body: *const Body) bool {
    const blink = stage.blinks.get(body.blink orelse return false) orelse return false;
    if (!(blink.period > 0)) return false;
    return @mod(stage.now - blink.offset, blink.period) >= blink.on;
}

/// Longest step, in seconds, so that what a show does depends little
/// on the times it is looked at.
const max_step = 1.0 / 60.0;

const rates = [_][2]Prop{
    .{ .position, .position_rate },
    .{ .attitude, .attitude_rate },
    .{ .zenith, .zenith_rate },
    .{ .date, .date_rate },
    .{ .frame, .animate },
};

/// Moves the clock to `to`: rates act, gradual changes progress.
pub fn advance(stage: *Stage, to: f64) void {
    const begin = stage.now;
    if (to <= begin) return;
    const count: usize = @intFromFloat(@max(1, @ceil((to - begin) / max_step)));
    for (1..count + 1) |i| {
        const part = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(count));
        stage.move(if (i == count) to else begin + (to - begin) * part);
    }
}

fn move(stage: *Stage, to: f64) void {
    const step = to - stage.now;
    stage.now = to;
    for (stage.bodies.items) |*body| {
        const spin = body.values.get(.turn_rate);
        if (vec.length(spin) > 0) {
            body.values.set(.attitude, orient.turned(body.values.get(.attitude), vec.scale(spin, step)));
        }
        const drift = body.values.get(.slide_rate);
        if (vec.length(drift) > 0) {
            const way = mat.apply(orient.toMatrix(body.values.get(.attitude)), vec.scale(drift, step));
            body.values.set(.position, vec.add(body.values.get(.position), way));
        }
        for (rates) |pair| {
            const rate = body.values.get(pair[1]);
            const slot = body.values.getPtr(pair[0]);
            for (slot, rate) |*value, speed| value.* += speed * step;
        }
    }
    var i: usize = 0;
    while (i < stage.tweens.items.len) {
        const tween = stage.tweens.items[i];
        if (to < tween.start) {
            i += 1;
            continue;
        }
        const span = tween.end - tween.start;
        const t = if (span <= 0) 1 else @min(1, (to - tween.start) / span);
        var value: [3]f64 = undefined;
        for (&value, tween.from, tween.to) |*slot, a, b| slot.* = a + (b - a) * t;
        const body = &stage.bodies.items[tween.body];
        body.values.set(tween.prop, value);
        if (tween.prop == .turn) body.values.set(.attitude, orient.turned(body.turn_base, value));
        if (to >= tween.end) _ = stage.tweens.swapRemove(i) else i += 1;
    }
    stage.orbit();
    for (stage.bodies.items) |*body| stage.follow(body);
    stage.leaveTrails();
}

/// Takes the solar system from other kernels, or null for the built-in
/// theories. What rides along keeps its place by its body.
pub fn setKernels(stage: *Stage, kernels: ?*Sky.Kernels) void {
    stage.sky.kernels = kernels;
    stage.sky_date = null;
}

/// Puts the solar system where the date has it, and those that ride
/// with a body along with it.
pub fn orbit(stage: *Stage) void {
    const jed = stage.bodies.items[observer].values.get(.date)[0];
    if (stage.sky_date == jed) return;
    for (stage.bodies.items, 0..) |*body, index| {
        const place = stage.sky.position(body.star orelse continue, jed);
        const way = vec.sub(place, body.values.get(.position));
        body.values.set(.position, place);
        stage.carry(@intCast(index), way);
    }
    stage.sky_date = jed;
}

fn carry(stage: *Stage, carrier: u32, way: vec.Vec) void {
    for (stage.bodies.items, 0..) |*body, index| {
        if (body.rides != carrier or body.star != null) continue;
        body.values.set(.position, vec.add(body.values.get(.position), way));
        for (stage.tweens.items) |*tween| {
            if (tween.body != index or tween.prop != .position) continue;
            tween.from = vec.add(tween.from, way);
            tween.to = vec.add(tween.to, way);
        }
    }
}

/// Trails are what the observer sees a body do, so they are kept as
/// seen from there.
fn leaveTrails(stage: *Stage) void {
    const eye = stage.bodies.items[observer].values.get(.position);
    for (stage.bodies.items) |*body| {
        if (body.trail) |*trail| trail.add(vec.sub(body.values.get(.position), eye));
    }
}

/// Goes to another body, by `until` if given, and stays with it.
pub fn goTo(stage: *Stage, index: u32, goal: u32, until: ?f64) error{OutOfMemory}!void {
    try stage.set(index, .position, stage.bodies.items[goal].values.get(.position), false, until, false);
    if (index != goal and stage.bodies.items[goal].star != null) stage.bodies.items[index].rides = goal;
}

/// How the body turns its own things for its rendering, and the lit
/// part of its disk. Null if it is not turned.
pub fn shown(stage: *const Stage, body: *const Body) ?struct { turn: mat.Mat, lit: f64 } {
    if (body.rendering != .disk and body.rendering != .phased) return null;
    const place = body.values.get(.position);
    const sight = vec.normalize(vec.sub(stage.bodies.items[observer].values.get(.position), place)) orelse return null;
    const sun = if (vec.normalize(vec.scale(place, -1))) |way| way else sight;
    // The raster disks lie in their x-z plane, and the phased ones
    // are lit from their -x side.
    const dark = vec.normalize(vec.sub(vec.scale(sight, vec.dot(sun, sight)), sun)) orelse blk: {
        const other: vec.Vec = if (@abs(sight[2]) < 0.9) .{ 0, 0, 1 } else .{ 1, 0, 0 };
        break :blk vec.normalize(vec.cross(other, sight)).?;
    };
    const up = vec.cross(dark, sight);
    return .{
        .turn = mat.transpose(.{ dark, sight, up }),
        .lit = if (body.rendering == .phased) (1 + vec.dot(sun, sight)) / 2 else 1,
    };
}

pub fn busy(stage: *const Stage) bool {
    return stage.tweens.items.len > 0;
}

/// Back to the startup values; shape and members stay.
pub fn resetBody(stage: *Stage, index: u32) void {
    stage.dropTweens(index, null);
    const body = &stage.bodies.items[index];
    body.values = defaults;
    body.focus = 3;
    body.sharp = false;
    body.passes = 1;
    body.lit = false;
    body.facing = null;
    body.blink = null;
    body.rides = null;
    if (body.star) |star| body.values.set(.position, stage.sky.position(star, stage.bodies.items[observer].values.get(.date)[0]));
    if (index == observer) body.values.set(.date, .{ default_date, 0, 0 });
}

/// Resets and erases everything.
pub fn resetAll(stage: *Stage) void {
    for (0..stage.bodies.items.len) |index| {
        stage.resetBody(@intCast(index));
        const body = &stage.bodies.items[index];
        body.drawn = null;
        body.rendering = .off;
        body.trail = null;
    }
    stage.orbit();
}

/// Takes away what the bodies of the solar system look like.
pub fn initBodies(stage: *Stage) void {
    for (stage.bodies.items) |*body| if (body.star != null) {
        body.members.clearRetainingCapacity();
        body.shape = null;
    };
}

pub fn addMember(stage: *Stage, parent: u32, child: u32) error{OutOfMemory}!void {
    const members = &stage.bodies.items[parent].members;
    if (std.mem.findScalar(u32, members.items, child) == null) try members.append(stage.arena, child);
}

/// Ends all memberships, or takes away all shapes but the built-in
/// objects', which no show file loads.
pub fn initialize(stage: *Stage, definitions: bool, memberships: bool) void {
    for (stage.bodies.items) |*body| {
        if (memberships) body.members.clearRetainingCapacity();
        if (definitions and !body.builtin) body.shape = null;
    }
}

pub fn removeMember(stage: *Stage, parent: u32, child: u32) void {
    const members = &stage.bodies.items[parent].members;
    if (std.mem.findScalar(u32, members.items, child)) |at| _ = members.orderedRemove(at);
}
