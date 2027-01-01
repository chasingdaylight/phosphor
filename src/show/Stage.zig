//! The state a show acts on: the observer, the declared objects, and the
//! gradual changes in progress. Times are seconds of one clock.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const physical = @import("../constants/physical.zig");
const act = @import("Action.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const attitude_mod = @import("attitude.zig");
const Sky = @import("../sky/Sky.zig");
const motion = @import("motion.zig");
const LensCover = @import("LensCover.zig");
const CoveLights = @import("CoveLights.zig");
const Strobe = @import("Strobe.zig");
const Tour = @import("Tour.zig");
const touring = @import("touring.zig");
const resetting = @import("reset.zig");
const changes = @import("change.zig");

const Stage = @This();

pub const Body = @import("Body.zig");
pub const Prop = Body.Prop;
pub const Values = Body.Values;
pub const Shape = Body.Shape;
pub const Facing = Body.Facing;
pub const defaults = Body.defaults;
pub const Change = changes.Change;
pub const change = changes.change;
pub const tourTo = touring.tourTo;
pub const resetBody = resetting.resetBody;
pub const resetAll = resetting.resetAll;
pub const initBodies = resetting.initBodies;
pub const initialize = resetting.initialize;

/// In seconds: lit for `on` of every `period`.
pub const Blink = struct { period: f64, on: f64, offset: f64 };

/// The date jumps by `days` every `every` seconds.
pub const DateStep = struct { days: f64, every: f64, next: f64 };

pub const Tween = struct {
    body: u32,
    prop: Prop,
    from: [3]f64,
    to: [3]f64,
    start: f64,
    end: f64,
};

/// J2000.0.
pub const default_date = physical.j2000;
pub const observer = 0;

arena: std.mem.Allocator,
bodies: std.ArrayList(Body) = .empty,
tweens: std.ArrayList(Tween) = .empty,
/// At most one per body.
tours: std.ArrayList(Tour) = .empty,
blinks: std.AutoHashMapUnmanaged(u8, Blink) = .empty,
sky: Sky = .{},
/// The date the solar system is placed for; null if some body is new.
sky_date: ?f64 = null,
now: f64 = 0,
cover: LensCover = .{},
/// The white house lights, on or off. They outshine the cove lights.
house: bool = false,
cove: CoveLights = .{},
strobe: Strobe = .{},
/// The projector beam.
beam_on: bool = true,
date_step: ?DateStep = null,
/// Receives every change made with `change`.
record: ?*changes.Record = null,

pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!Stage {
    var stage: Stage = .{ .arena = arena };
    try stage.bodies.append(arena, .{ .name = "" });
    stage.resetBody(observer);
    return stage;
}

/// The object of that name that all show files know.
pub fn find(stage: *const Stage, name: []const u8) ?u32 {
    return stage.findOf(name, null);
}

/// The object a show file means by the name: its own first, then the one that
/// all know.
pub fn findIn(stage: *const Stage, name: []const u8, file: u32) ?u32 {
    return stage.findOf(name, file) orelse stage.find(name);
}

pub fn findOf(stage: *const Stage, name: []const u8, owner: ?u32) ?u32 {
    for (stage.bodies.items[1..], 1..) |body, index| {
        if (body.owner == owner and std.ascii.eqlIgnoreCase(body.name, name)) return @intCast(index);
    }
    return null;
}

/// The object of that name, created if missing.
pub fn declare(stage: *Stage, name: []const u8) error{OutOfMemory}!u32 {
    return stage.declareFor(name, null);
}

/// With an owner, the object is known only to that show file.
pub fn declareFor(stage: *Stage, name: []const u8, owner: ?u32) error{OutOfMemory}!u32 {
    if (stage.findOf(name, owner)) |index| return index;
    const body: Body = .{ .name = try std.ascii.allocLowerString(stage.arena, name), .owner = owner };
    for (stage.bodies.items[1..], 1..) |*place, index| if (place.name.len == 0) {
        place.* = body;
        return @intCast(index);
    };
    try stage.bodies.append(stage.arena, body);
    return @intCast(stage.bodies.items.len - 1);
}

/// Removes the objects that only this show file knows.
pub fn removeOwned(stage: *Stage, owner: u32) void {
    for (stage.bodies.items[1..], 1..) |body, index| {
        if (body.owner == owner) stage.remove(@intCast(index));
    }
}

fn remove(stage: *Stage, index: u32) void {
    stage.dropTweens(index, null);
    for (stage.bodies.items, 0..) |*body, other| {
        stage.removeMember(@intCast(other), index);
        if (body.attached_to == index) body.attached_to = null;
        if (body.facing) |facing| switch (facing.goal) {
            .body => |goal| if (goal == index) {
                body.facing = null;
            },
            .point, .attitude => {},
        };
    }
    stage.bodies.items[index] = .{ .name = "" };
}

/// The Julian date of the show.
pub fn date(stage: *const Stage) f64 {
    return stage.bodies.items[observer].values.get(.date)[0];
}

/// Advances the things in the theater, which follow operator time.
pub fn advanceRoom(stage: *Stage, seconds: f64) void {
    stage.cover.advance(seconds);
    stage.cove.advance(seconds);
    stage.strobe.advance(seconds);
}

/// Whether any of them changes now.
pub fn roomChanges(stage: *const Stage) bool {
    return stage.cover.moving() or stage.cove.fading or stage.strobe.age != null;
}

/// Overall brightness, 0 to 1; 0 with the beam off.
pub fn light(stage: *const Stage) f32 {
    if (!stage.beam_on) return 0;
    return @floatCast(stage.bodies.items[observer].values.get(.brightness)[0] / 100);
}

/// Brightness of the trails, 0 to 1.
pub fn trailLight(stage: *const Stage) f32 {
    return @floatCast(stage.bodies.items[observer].values.get(.trails)[0] / 100);
}

pub fn dropTweens(stage: *Stage, body: u32, prop: ?Prop) void {
    if (prop == null or prop.? == .position) {
        if (touring.tourOf(stage, body)) |at| _ = stage.tours.swapRemove(at);
    }
    var i: usize = 0;
    while (i < stage.tweens.items.len) {
        const tween = stage.tweens.items[i];
        if (tween.body == body and (prop == null or tween.prop == prop.?)) {
            _ = stage.tweens.swapRemove(i);
        } else i += 1;
    }
}

/// Sets a value now, or moves it there by `until`.
pub fn set(stage: *Stage, body: u32, prop: Prop, value: [3]f64, relative: bool, until: ?f64) error{OutOfMemory}!void {
    const item = &stage.bodies.items[body];
    switch (prop) {
        .brightness => stage.ownBrightness(body),
        .position => if (!relative) {
            item.attached_to = null;
            // As for a spin, below.
            if (item.moved_at < stage.now) for ([_]Prop{ .position_rate, .slide_rate }) |drift| stage.halt(body, drift);
        },
        .attitude => {
            item.facing = null;
            stage.dropTweens(body, .turn);
            // A guess: shows spin a body, then give its attitude with no stop
            // between, and expect it to hold still.
            if (!relative and item.spun_at < stage.now) for ([_]Prop{ .attitude_rate, .turn_rate }) |spin| stage.halt(body, spin);
        },
        // One kind of spin or drift replaces the others.
        .attitude_rate, .turn_rate => {
            item.spun_at = stage.now;
            for ([_]Prop{ .attitude_rate, .turn_rate }) |other| {
                if (other != prop) stage.halt(body, other);
            }
        },
        .position_rate, .slide_rate => {
            item.moved_at = stage.now;
            for ([_]Prop{ .position_rate, .slide_rate }) |other| {
                if (other != prop) stage.halt(body, other);
            }
        },
        .date_rate => stage.date_step = null,
        else => {},
    }
    const from = item.values.get(prop);
    stage.dropTweens(body, prop);
    var to = value;
    if (relative) {
        for (&to, from) |*slot, base| slot.* += base;
    }
    // Each angle goes the short way. A guess, but needed by shows that follow
    // the sky past 12 hours in small steps.
    if (!relative and (prop == .attitude or prop == .zenith)) to = attitude_mod.closestTo(to, from);
    const end = until orelse stage.now;
    if (end <= stage.now) {
        stage.bodies.items[body].values.set(prop, to);
        return;
    }
    try stage.tweens.append(stage.arena, .{ .body = body, .prop = prop, .from = from, .to = to, .start = stage.now, .end = end });
}

/// Ends a motion or a rate at once.
pub fn halt(stage: *Stage, body: u32, prop: Prop) void {
    stage.dropTweens(body, prop);
    stage.bodies.items[body].values.set(prop, .{ 0, 0, 0 });
}

/// Gives a body its own brightness, starting from what it has as a member.
pub fn ownBrightness(stage: *Stage, index: u32) void {
    const body = &stage.bodies.items[index];
    if (index == observer or body.own_brightness) return;
    body.values.set(.brightness, .{ stage.brightness(index, 0), 0, 0 });
    body.own_brightness = true;
}

/// Percent. A body without its own brightness has that of the first body it
/// is a member of.
fn brightness(stage: *const Stage, index: u32, depth: usize) f64 {
    const body = &stage.bodies.items[index];
    if (!body.own_brightness and depth < limits.nesting) {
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
    if (until == null or until.? <= stage.now) return stage.set(index, .attitude, attitude_mod.turned(base, by), false, null);
    stage.dropTweens(index, .attitude);
    body.facing = null;
    body.turn_base = base;
    body.values.set(.turn, .{ 0, 0, 0 });
    try stage.set(index, .turn, by, false, until);
}

/// Moves a body along its own axes, by `until` if given; `tour` is 0 outside
/// a tour.
pub fn slide(stage: *Stage, index: u32, by: [3]f64, until: ?f64, tour: u32) error{OutOfMemory}!void {
    const attitude = stage.bodies.items[index].values.get(.attitude);
    const offset = mat.apply(attitude_mod.toMatrix(attitude), by);
    if (tour != 0) return stage.tourTo(index, tour, offset, true, until);
    try stage.set(index, .position, offset, true, until);
}

/// Ends the motions of `props`, slowing down by `until` if given.
pub fn stop(stage: *Stage, index: u32, props: []const Prop, until: ?f64) error{OutOfMemory}!void {
    for (props) |prop| {
        const speed = stage.bodies.items[index].values.get(prop);
        stage.dropTweens(index, prop);
        // Only the motion in use: setting one kind ends the others.
        if (vec.length(speed) > 0) try stage.set(index, prop, .{ 0, 0, 0 }, false, until);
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
    stage.updateFacing(body);
}

fn updateFacing(stage: *const Stage, body: *Body) void {
    const facing = body.facing orelse return;
    const now = body.values.get(.attitude);
    const goal: [3]f64 = switch (facing.goal) {
        .attitude => |angles| angles,
        .point, .body => blk: {
            const point = switch (facing.goal) {
                .point => |point| point,
                // For objects in dome space, the observer is at the origin.
                .body => |other| if (other == observer and body.draw_frame == .obstinate)
                    vec.Vec{ 0, 0, 0 }
                else
                    stage.bodies.items[other].values.get(.position),
                .attitude => unreachable,
            };
            const ra_dec = attitude_mod.toRaDec(vec.sub(point, body.values.get(.position))) orelse return;
            break :blk .{ ra_dec[0], ra_dec[1], stage.rollOf(facing, now[2]) };
        },
    };
    const span = facing.end - facing.start;
    const t = if (span <= 0) 1 else (stage.now - facing.start) / span;
    body.values.set(.attitude, attitude_mod.blend(facing.from, goal, t));
    if (t >= 1 and facing.goal == .attitude) body.facing = null;
}

fn rollOf(stage: *const Stage, facing: Facing, now: f64) f64 {
    const roll = facing.roll orelse return now;
    return if (roll.rate) facing.from[2] + roll.angle * (stage.now - facing.start) else roll.angle;
}

pub fn blinkedOff(stage: *const Stage, body: *const Body) bool {
    const blink = stage.blinks.get(body.blink orelse return false) orelse return false;
    if (!(blink.period > 0)) return false;
    return @mod(stage.now - blink.offset, blink.period) >= blink.on;
}

/// Longest step in seconds, so that a show depends little on when it is
/// looked at.
const max_step = 1.0 / 60.0;

/// Moves the clock to `to`: applies rates and gradual changes.
pub fn advance(stage: *Stage, to: f64) void {
    const begin = stage.now;
    if (to <= begin) return;
    const count: usize = @intFromFloat(std.math.clamp(@ceil((to - begin) / max_step), 1, limits.advance_steps));
    for (1..count + 1) |i| {
        const part = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(count));
        stage.move(if (i == count) to else begin + (to - begin) * part);
    }
}

fn move(stage: *Stage, to: f64) void {
    const step = to - stage.now;
    stage.now = to;
    for (stage.bodies.items) |*body| motion.move(body, step);
    if (stage.date_step) |*it| if (it.next <= to) {
        // All steps at once: a tiny `every` would never get there one by one.
        const steps = @floor((to - it.next) / it.every) + 1;
        stage.bodies.items[observer].values.getPtr(.date)[0] += it.days * steps;
        it.next = @max(it.next + steps * it.every, std.math.nextAfter(f64, to, std.math.inf(f64)));
    };
    var i: usize = 0;
    while (i < stage.tweens.items.len) {
        const tween = stage.tweens.items[i];
        const span = tween.end - tween.start;
        const t = @min(1, (to - tween.start) / span);
        var value: [3]f64 = undefined;
        for (&value, tween.from, tween.to) |*slot, a, b| slot.* = a + (b - a) * t;
        const body = &stage.bodies.items[tween.body];
        body.values.set(tween.prop, value);
        if (tween.prop == .turn) body.values.set(.attitude, attitude_mod.turned(body.turn_base, value));
        if (to >= tween.end) _ = stage.tweens.swapRemove(i) else i += 1;
    }
    i = 0;
    while (i < stage.tours.items.len) {
        const tour = &stage.tours.items[i];
        stage.bodies.items[tour.body].values.set(.position, tour.at(to));
        if (to >= tour.last().time) _ = stage.tours.swapRemove(i) else i += 1;
    }
    stage.updateSolarSystem();
    for (stage.bodies.items) |*body| stage.updateFacing(body);
    stage.extendTrails();
}

/// Changes the solar system. Riders keep their place by their body.
pub fn setSky(stage: *Stage, sky: Sky) void {
    stage.sky = sky;
    stage.sky_date = null;
}

/// Moves the solar system to its places for the date, with all riders.
pub fn updateSolarSystem(stage: *Stage) void {
    const jed = stage.date();
    if (stage.sky_date == jed) return;
    for (stage.bodies.items, 0..) |*body, index| {
        const place = stage.sky.position(body.sky_body orelse continue, jed);
        const offset = vec.sub(place, body.values.get(.position));
        body.values.set(.position, place);
        stage.moveAttached(@intCast(index), offset);
    }
    stage.sky_date = jed;
}

fn moveAttached(stage: *Stage, carrier: u32, offset: vec.Vec) void {
    for (stage.bodies.items, 0..) |*body, index| {
        if (body.attached_to != carrier or body.sky_body != null) continue;
        body.values.set(.position, vec.add(body.values.get(.position), offset));
        for (stage.tweens.items) |*tween| {
            if (tween.body != index or tween.prop != .position) continue;
            tween.from = vec.add(tween.from, offset);
            tween.to = vec.add(tween.to, offset);
        }
    }
}

/// Trails show what the observer sees a body do, so they are kept relative to
/// the observer.
fn extendTrails(stage: *Stage) void {
    const eye = stage.bodies.items[observer].values.get(.position);
    for (stage.bodies.items) |*body| {
        if (body.trail) |*trail| trail.add(vec.sub(body.values.get(.position), eye), stage.now);
    }
}

/// Goes to another body, by `until` if given, and stays with it; `tour` is 0
/// outside a tour.
pub fn goTo(stage: *Stage, index: u32, goal: u32, until: ?f64, tour: u32) error{OutOfMemory}!void {
    const place = stage.bodies.items[goal].values.get(.position);
    if (tour != 0) try stage.tourTo(index, tour, place, false, until) else try stage.set(index, .position, place, false, until);
    if (index != goal and stage.bodies.items[goal].sky_body != null) stage.bodies.items[index].attached_to = goal;
}

/// The viewpoint: the place of the observer, backed away from.
fn viewpoint(stage: *const Stage) vec.Vec {
    const values = &stage.bodies.items[observer].values;
    const away = mat.apply(attitude_mod.toMatrix(values.get(.attitude)), .{ values.get(.backaway)[0], 0, 0 });
    return vec.sub(values.get(.position), away);
}

/// Maps the space of the shape and members of a body to its frame. For a body
/// shown as a dot this space is its orbit, as on the Digistar: a circle of
/// one meter around the origin is its path, and one meter on +x is the body.
pub fn placement(stage: *const Stage, body: *const Body) mat.Affine {
    const own = mat.scaled(attitude_mod.toMatrix(body.values.get(.attitude)), body.values.get(.scale));
    const place = body.values.get(.position);
    if (body.rendering == .dot) if (body.sky_body) |star| {
        const jed = stage.date();
        if (stage.sky.orbit(star, jed)) |way| if (way.stretch()) |stretch| {
            const toward = vec.scale(way.to_body, 1.0 / physical.light_year);
            return .{ .m = mat.mul(stretch, own), .t = vec.sub(place, toward) };
        };
    };
    return .{ .m = own, .t = place };
}

/// The turn that the rendering of the body gives its shape, and the lit part
/// of its disk. Null if it is not turned.
pub fn shown(stage: *const Stage, body: *const Body) ?struct { turn: mat.Mat, lit: f64 } {
    if (body.rendering != .disk and body.rendering != .phased) return null;
    const place = body.values.get(.position);
    const sight = vec.normalize(vec.sub(stage.viewpoint(), place)) orelse return null;
    const sun = if (vec.normalize(vec.scale(place, -1))) |way| way else sight;
    // Raster disks lie in their x-z plane; phased ones are lit from -x.
    const across = vec.sub(vec.scale(sight, vec.dot(sun, sight)), sun);
    // Seen along the light of the Sun, as the Sun itself always is, only
    // rounding errors are left of it.
    const dark = if (vec.length(across) > 1e-9) vec.normalize(across).? else blk: {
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
    return stage.tweens.items.len > 0 or stage.tours.items.len > 0;
}

pub fn addMember(stage: *Stage, parent: u32, child: u32) error{OutOfMemory}!void {
    const members = &stage.bodies.items[parent].members;
    if (std.mem.findScalar(u32, members.items, child) == null) try members.append(stage.arena, child);
}

pub fn removeMember(stage: *Stage, parent: u32, child: u32) void {
    const members = &stage.bodies.items[parent].members;
    if (std.mem.findScalar(u32, members.items, child)) |at| _ = members.orderedRemove(at);
}
