//! The state a show acts on: the observer, the declared objects and
//! the gradual changes in progress. Times are seconds of one clock.
const std = @import("std");
const Model = @import("../model/Model.zig");
const act = @import("Action.zig");

const Stage = @This();

pub const Prop = act.Prop;
pub const Values = std.EnumArray(Prop, [3]f64);

/// A model, or the frames of an animation; a missing frame is null.
pub const Shape = struct {
    frames: []const ?*const Model,
};

pub const Body = struct {
    /// Lower case.
    name: []const u8,
    values: Values = defaults,
    shape: ?*const Shape = null,
    drawn: ?act.Frame = null,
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
    var from = stage.bodies.items[body].values.get(prop);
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

const rates = [_][2]Prop{
    .{ .position, .position_rate },
    .{ .attitude, .attitude_rate },
    .{ .zenith, .zenith_rate },
    .{ .date, .date_rate },
    .{ .frame, .animate },
};

/// Moves the clock to `to`: rates act, gradual changes progress.
pub fn advance(stage: *Stage, to: f64) void {
    const step = to - stage.now;
    if (step <= 0) return;
    stage.now = to;
    for (stage.bodies.items) |*body| {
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
        stage.bodies.items[tween.body].values.set(tween.prop, value);
        if (to >= tween.end) _ = stage.tweens.swapRemove(i) else i += 1;
    }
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
    if (index == observer) body.values.set(.date, .{ default_date, 0, 0 });
}

/// Resets and erases everything.
pub fn resetAll(stage: *Stage) void {
    for (0..stage.bodies.items.len) |index| {
        stage.resetBody(@intCast(index));
        stage.bodies.items[index].drawn = null;
    }
}

pub fn addMember(stage: *Stage, parent: u32, child: u32) error{OutOfMemory}!void {
    const members = &stage.bodies.items[parent].members;
    if (std.mem.findScalar(u32, members.items, child) == null) try members.append(stage.arena, child);
}

pub fn removeMember(stage: *Stage, parent: u32, child: u32) void {
    const members = &stage.bodies.items[parent].members;
    if (std.mem.findScalar(u32, members.items, child)) |at| _ = members.orderedRemove(at);
}
