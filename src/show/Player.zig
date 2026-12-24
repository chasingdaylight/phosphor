//! Runs show files against a stage: every file playing has its own
//! clock, and their commands are applied in time order.
const std = @import("std");
const Script = @import("Script.zig");
const Stage = @import("Stage.zig");
const Library = @import("Library.zig");
const act = @import("Action.zig");

const Player = @This();

pub const Site = struct { latitude: f64, longitude: f64 };

const Runner = struct {
    script: Script,
    /// Stage time at which the file's clock read 0.
    start: f64,
    /// File seconds per stage second.
    rate: f64,
    next: usize = 0,
    where: Library.Where,
    touring: bool = false,

    fn done(runner: Runner) bool {
        return runner.next >= runner.script.cues.len;
    }

    fn stageTime(runner: Runner, time: f64) f64 {
        return runner.start + time / runner.rate;
    }
};

arena: std.mem.Allocator,
stage: Stage,
library: *Library,
site: Site,
runners: std.ArrayList(Runner) = .empty,
/// What could not be done, with how often.
notes: std.array_hash_map.String(usize) = .empty,

/// Everything the player makes lives in `arena`.
pub fn init(arena: std.mem.Allocator, library: *Library, site: Site) error{OutOfMemory}!Player {
    return .{ .arena = arena, .stage = try .init(arena), .library = library, .site = site };
}

fn note(player: *Player, comptime format: []const u8, args: anytype) error{OutOfMemory}!void {
    const key = try player.arena.print(format, args);
    const slot = try player.notes.getOrPutValue(player.arena, key, 0);
    slot.value_ptr.* += 1;
}

const Includes = struct {
    library: *Library,
    where: Library.Where,

    fn read(context: *anyopaque, _: std.mem.Allocator, name: []const u8) error{OutOfMemory}!?[]const u8 {
        const includes: *Includes = @ptrCast(@alignCast(context));
        const found = try includes.library.text(name, includes.where, ".inc") orelse return null;
        return found.bytes;
    }
};

/// Starts a show file now. False if it is not found or not text.
pub fn play(player: *Player, name: []const u8, where: Library.Where, rate: f64) error{OutOfMemory}!bool {
    const found = try player.library.text(name, where, ".sfa") orelse return false;
    var includes: Includes = .{ .library = player.library, .where = .{ .directory = where.directory, .beside = found.beside } };
    const script = Script.parse(player.arena, found.bytes, .{ .context = &includes, .read = Includes.read }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.IsBinary => return false,
    };
    for (script.problems) |problem| try player.note("line refused: {t}", .{problem.err});
    try player.runners.append(player.arena, .{
        .script = script,
        .start = player.stage.now,
        .rate = if (rate > 0) rate else 1,
        .where = includes.where,
    });
    return true;
}

pub fn finished(player: *const Player) bool {
    for (player.runners.items) |runner| {
        if (!runner.done()) return false;
    }
    return !player.stage.busy();
}

/// Runs everything due up to stage time `to`.
pub fn advance(player: *Player, to: f64) error{OutOfMemory}!void {
    while (true) {
        var best: ?usize = null;
        var best_time = to;
        for (player.runners.items, 0..) |runner, index| {
            if (runner.done()) continue;
            const time = runner.stageTime(runner.script.cues[runner.next].time);
            if (time < best_time or (best == null and time <= best_time)) {
                best = index;
                best_time = time;
            }
        }
        const index = best orelse break;
        player.stage.advance(best_time);
        const cue = player.runners.items[index].script.cues[player.runners.items[index].next];
        player.runners.items[index].next += 1;
        try player.apply(index, cue);
    }
    player.stage.advance(to);
}

/// The object of that name. The standard library's objects exist
/// without a declaration; the star field is drawn, dark, from the
/// start (shows fade it up, so its startup brightness is taken as 0).
fn object(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (player.stage.find(name)) |index| return index;
    const builtin = try player.arena.print("ad:{s}", .{name});
    const shape = try player.library.shape(builtin, .{ .beside = "." }) orelse {
        try player.note("unknown object: {s}", .{name});
        return null;
    };
    const index = try player.stage.declare(name);
    const body = &player.stage.bodies.items[index];
    body.shape = shape;
    if (std.ascii.eqlIgnoreCase(name, "stars")) {
        body.drawn = .stellar;
        body.values.set(.brightness, .{ 0, 0, 0 });
    }
    return index;
}

/// Greenwich mean sidereal time in degrees.
fn siderealDegrees(jed: f64) f64 {
    return @mod(280.46061837 + 360.98564736629 * (jed - Stage.default_date), 360);
}

fn apply(player: *Player, index: usize, cue: Script.Cue) error{OutOfMemory}!void {
    const stage = &player.stage;
    const runner = player.runners.items[index];
    const until: ?f64 = if (cue.until) |time| runner.stageTime(time) else null;
    switch (cue.action) {
        .declare => |it| _ = try stage.declare(it.name),
        .picture => |it| {
            const body = try player.object(it.name) orelse return;
            const shape = try player.library.shape(it.path, runner.where);
            if (shape == null) try player.note("file not found: {s}", .{it.path});
            stage.bodies.items[body].shape = shape;
        },
        .ibid => |it| {
            const body = try player.object(it.name) orelse return;
            const source = try player.object(it.other) orelse return;
            stage.bodies.items[body].shape = stage.bodies.items[source].shape;
        },
        .undefine => |name| if (try player.object(name)) |body| {
            stage.bodies.items[body].shape = null;
        },
        .set => |it| {
            const body = if (it.target) |name| try player.object(name) orelse return else Stage.observer;
            try stage.set(body, it.prop, it.value, it.relative, until, runner.touring and it.prop == .position);
        },
        .terrestrial => |it| {
            const latitude = if (it.here) player.site.latitude else it.latitude;
            const longitude = if (it.here) player.site.longitude else it.longitude;
            const date = stage.bodies.items[Stage.observer].values.get(.date)[0];
            const ra = @mod(siderealDegrees(date) + longitude, 360);
            try stage.set(Stage.observer, .attitude, .{ ra, latitude, it.heading }, false, until, false);
        },
        .goto_object => |it| {
            const body = if (it.target) |name| try player.object(name) orelse return else Stage.observer;
            const goal = stage.find(it.name) orelse return player.note("goto object: {s}", .{it.name});
            try stage.set(body, .position, stage.bodies.items[goal].values.get(.position), false, until, false);
        },
        .draw => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].drawn = it.frame;
        },
        .erase => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].drawn = null;
        },
        .erase_all => for (stage.bodies.items) |*body| {
            body.drawn = null;
        },
        .member_add => |it| {
            const parent = try player.object(it.name) orelse return;
            const child = try player.object(it.other) orelse return;
            if (parent != child) try stage.addMember(parent, child);
        },
        .member_remove => |it| {
            const parent = try player.object(it.name) orelse return;
            const child = try player.object(it.other) orelse return;
            stage.removeMember(parent, child);
        },
        .member_none => |name| if (try player.object(name)) |body| {
            stage.bodies.items[body].members.clearRetainingCapacity();
        },
        .focus => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].focus = it.level;
        },
        .sharp => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].sharp = it.on;
        },
        .passes => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].passes = it.count;
        },
        .reset => |target| if (target) |name| {
            if (try player.object(name)) |body| stage.resetBody(body);
        } else stage.resetAll(),
        .directory => |directory| player.runners.items[index].where.directory = directory,
        .play => |it| if (!try player.play(it.path, runner.where, it.clock * runner.rate)) {
            try player.note("show not found: {s}", .{it.path});
        },
        .include => |name| try player.note("include not read: {s}", .{name}),
        .tour_begin => player.runners.items[index].touring = true,
        .tour_end => player.runners.items[index].touring = false,
        .end => player.runners.items[index].next = runner.script.cues.len,
        .ignored => {},
        .unsupported => try player.note("not interpreted yet: {t}", .{cue.verb}),
    }
}
