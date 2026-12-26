//! Runs show files against a stage: every file playing has its own
//! clock, and their commands are applied in time order.
const std = @import("std");
const Script = @import("Script.zig");
const Stage = @import("Stage.zig");
const Library = @import("Library.zig");
const act = @import("Action.zig");
const glyphs = @import("glyphs.zig");
const lex = @import("lex.zig");
const parser = @import("parse.zig");
const report = @import("report.zig");
const ButtonBox = @import("ButtonBox.zig");
const Sky = @import("../sky/Sky.zig");
const Trail = @import("Trail.zig");
const Model = @import("../model/Model.zig");

const Player = @This();

pub const Site = struct { latitude: f64, longitude: f64 };

const Runner = struct {
    name: []const u8 = "",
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

/// A line for the operator.
pub const Message = struct {
    kind: enum { message, problem },
    /// Stage time.
    time: f64,
    text: []const u8,
};

/// The runner of commands typed live: no file, stage time as clock.
const live = 0;

arena: std.mem.Allocator,
stage: Stage,
library: *Library,
site: Site,
runners: std.ArrayList(Runner) = .empty,
/// What could not be done, with how often.
notes: std.array_hash_map.String(usize) = .empty,
messages: std.ArrayList(Message) = .empty,
box: ButtonBox = .{},
/// Whether `pause` holds the show; without an operator it must not.
holds: bool = false,
paused: bool = false,

/// Everything the player makes lives in `arena`.
pub fn init(arena: std.mem.Allocator, library: *Library, site: Site) error{OutOfMemory}!Player {
    var player: Player = .{ .arena = arena, .stage = try .init(arena), .library = library, .site = site };
    try player.runners.append(arena, .{
        .script = .{ .cues = &.{}, .problems = &.{} },
        .start = 0,
        .rate = 1,
        .where = .{ .beside = library.root },
    });
    return player;
}

fn note(player: *Player, comptime format: []const u8, args: anytype) error{OutOfMemory}!void {
    const key = try player.arena.print(format, args);
    const slot = try player.notes.getOrPutValue(player.arena, key, 0);
    slot.value_ptr.* += 1;
    if (slot.value_ptr.* == 1) try player.say(.problem, key);
}

fn say(player: *Player, kind: @FieldType(Message, "kind"), words: []const u8) error{OutOfMemory}!void {
    try player.messages.append(player.arena, .{ .kind = kind, .time = player.stage.now, .text = words });
}

/// Show files still running.
pub fn playing(player: *const Player) usize {
    var running: usize = 0;
    for (player.runners.items) |runner| running += @intFromBool(!runner.done());
    return running;
}

/// The library or the site has moved.
pub fn resettle(player: *Player, site: Site) void {
    player.site = site;
    player.runners.items[live].where.beside = player.library.root;
}

/// Where names in live commands are looked for.
pub fn whereLive(player: *const Player) Library.Where {
    return player.runners.items[live].where;
}

/// Carries out one line typed by the operator, now.
pub fn command(player: *Player, words: []const u8) (parser.Error || error{OutOfMemory})!void {
    const line = try lex.split(player.arena, try player.arena.dupe(u8, words));
    if (line.words.len == 0) return;
    const parsed = try parser.parse(line);
    const now = player.stage.now;
    const until: ?f64 = blk: {
        const option = line.option(.until) orelse break :blk null;
        if (option.args.len == 0) break :blk null;
        const time = lex.parseTime(option.args[0]) orelse return error.BadValue;
        break :blk if (time.relative) now + time.seconds else time.seconds;
    };
    try player.apply(live, .{ .time = now, .until = until, .verb = parsed.verb, .action = parsed.action, .line = 0 });
}

/// Does what a button of the box is programmed for.
pub fn press(player: *Player, number: u8) error{OutOfMemory}!void {
    if (number == ButtonBox.count) return player.box.nextLevel();
    const cue: Script.Cue = .{ .time = player.stage.now, .until = null, .verb = .buttons, .action = .ignored, .line = 0 };
    switch (player.box.get(number).job) {
        .none => {},
        .level => |level| player.box.level = @max(1, level),
        .pause => player.paused = !player.paused,
        .play => |name| if (!try player.play(name, player.whereLive(), 1)) try player.note("show not found: {s}", .{name}),
        .object => |it| {
            var action = cue;
            const index = try player.object(it.name) orelse return;
            action.action = if (player.stage.bodies.items[index].drawn != null) .{ .erase = it } else .{ .draw = it };
            try player.apply(live, action);
        },
        .body => |it| {
            const body = &player.stage.bodies.items[try player.starOf(it.name) orelse return];
            var action = cue;
            action.action = if (it.trail)
                .{ .trail = .{ .name = it.name, .on = body.trail == null } }
            else
                .{ .body = .{ .name = it.name, .rendering = if (body.rendering == .off) .dot else .off } };
            try player.apply(live, action);
        },
    }
}

fn program(player: *Player, change: act.Buttons, where: Library.Where) error{OutOfMemory}!void {
    const box = &player.box;
    switch (change) {
        .on => box.on = true,
        .off => box.on = false,
        .clear_all => box.buttons.clearRetainingCapacity(),
        .level => |level| box.level = @max(1, level),
        .clear => |it| box.clear(it.level, it.number),
        .label => |it| if (try box.at(player.arena, it.level, it.number)) |button| {
            button.label = it.text;
        },
        .job => |it| if (try box.at(player.arena, it.level, it.number)) |button| {
            button.job = it.job;
            // The file may use a folder the operator is not in.
            if (it.job == .play) button.job = .{ .play = try player.library.absolute(it.job.play, where) };
        },
    }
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
        .name = try player.arena.dupe(u8, name),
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
        if (player.paused) return;
    }
    player.stage.advance(to);
}

/// The object of that name. The standard library's objects exist
/// without a declaration; the star field is drawn, dark, from the
/// start (shows fade it up, so its startup brightness is taken as 0).
fn object(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (player.stage.find(name)) |index| return index;
    if (try player.standard(name)) |index| return index;
    try player.note("unknown object: {s}", .{name});
    return null;
}

/// An object that something goes to or faces.
fn goalOf(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    return player.stage.find(name) orelse if (Sky.Name.find(name)) |body| try player.heavenly(name, body) else null;
}

/// A body of the solar system by its name.
fn starOf(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    const index = try player.goalOf(name);
    if (index != null and player.stage.bodies.items[index.?].star != null) return index;
    try player.note("unknown body: {s}", .{name});
    return null;
}

/// Makes an object of the standard library, if there is one of that
/// name.
fn standard(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (Sky.Name.find(name)) |which| return try player.heavenly(name, which);
    const builtin = try player.arena.print("ad:{s}", .{name});
    const shape = try player.library.shape(builtin, .{ .beside = "." }) orelse return null;
    const index = try player.stage.declare(name);
    const body = &player.stage.bodies.items[index];
    body.shape = shape;
    body.builtin = true;
    if (std.ascii.eqlIgnoreCase(name, "stars")) {
        body.drawn = .stellar;
        body.values.set(.brightness, .{ 0, 0, 0 });
        body.lit = true;
    }
    return index;
}

/// A body of the solar system. What the Digistar gave it to show is
/// not known; a dot, until the show says otherwise.
fn heavenly(player: *Player, name: []const u8, which: Sky.Name) error{OutOfMemory}!u32 {
    const index = try player.stage.declare(name);
    const body = &player.stage.bodies.items[index];
    body.star = which;
    body.shape = try player.library.shape("ad:dot", .{ .beside = "." });
    const jed = player.stage.bodies.items[Stage.observer].values.get(.date)[0];
    body.values.set(.position, player.stage.sky.position(which, jed));
    if (player.stage.sky.lacks(which, jed)) try player.note("{s} is not in the kernels at this date; it goes by the built-in theories", .{name});
    return index;
}

/// The body a command acts on: the observer if it names none.
fn actor(player: *Player, target: ?[]const u8) error{OutOfMemory}!?u32 {
    return if (target) |name| player.object(name) else Stage.observer;
}

fn textShape(player: *Player, text: []const u8) error{OutOfMemory}!*const Stage.Shape {
    const model = try player.arena.create(Model);
    model.* = try glyphs.model(player.arena, text);
    const frames = try player.arena.alloc(?*const Model, 1);
    frames[0] = model;
    const shape = try player.arena.create(Stage.Shape);
    shape.* = .{ .frames = frames };
    return shape;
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
        // Declaring a standard object, which is there from the start,
        // does not empty it.
        .declare => |it| if (stage.find(it.name) == null) {
            if (try player.standard(it.name) == null) _ = try stage.declare(it.name);
        },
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
            const goal = try player.goalOf(it.name) orelse return player.note("goto object: {s}", .{it.name});
            try stage.goTo(body, goal, until);
        },
        .turn => |it| if (try player.actor(it.target)) |body| try stage.turn(body, it.by, until),
        .slide => |it| if (try player.actor(it.target)) |body| try stage.slide(body, it.by, until),
        .goto_stop => |target| if (try player.actor(target)) |body| {
            try stage.stop(body, &.{ .position_rate, .slide_rate }, until);
        },
        .attitude_stop => |target| if (try player.actor(target)) |body| {
            try stage.stop(body, &.{ .attitude_rate, .turn_rate }, until);
        },
        .face => |it| {
            const body = try player.actor(it.target) orelse return;
            stage.face(body, .{
                .goal = switch (it.goal) {
                    .observer => .{ .body = Stage.observer },
                    .object => |name| .{ .body = try player.goalOf(name) orelse return player.note("face object: {s}", .{name}) },
                    .point => |point| .{ .point = point },
                    .attitude => |angles| .{ .attitude = angles },
                },
                .roll = it.roll,
                .end = until orelse stage.now,
            });
        },
        .face_stop => |target| if (try player.actor(target)) |body| {
            stage.bodies.items[body].facing = null;
        },
        .characters => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].shape = try player.textShape(it.text);
        },
        .blink => |it| if (try player.object(it.name)) |body| {
            stage.bodies.items[body].blink = it.group;
        },
        .blink_group => |it| try stage.blinks.put(player.arena, it.group, .{ .period = it.period, .on = it.on, .offset = it.offset }),
        .init_bodies => stage.initBodies(),
        .body => |it| if (try player.starOf(it.name)) |body| {
            const item = &stage.bodies.items[body];
            item.rendering = it.rendering;
            item.drawn = if (it.rendering == .off) null else .stellar;
        },
        .trail => |it| if (try player.starOf(it.name)) |body| {
            stage.bodies.items[body].trail = if (it.on) try .init(player.arena) else null;
        },
        .initialize => |it| stage.initialize(it.definitions, it.memberships),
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
        .message => |words| try player.say(.message, words),
        .report => |it| {
            const body = try player.actor(it.target) orelse return;
            const words = try report.text(player.arena, stage, it.what, body) orelse return;
            try player.say(.message, words);
        },
        .buttons => |change| try player.program(change, runner.where),
        .pause => player.paused = player.holds,
        .@"continue" => player.paused = false,
        .stop => for (player.runners.items) |*each| {
            each.next = each.script.cues.len;
        },
        .tour_begin => player.runners.items[index].touring = true,
        .tour_end => player.runners.items[index].touring = false,
        .end => player.runners.items[index].next = runner.script.cues.len,
        .ignored => {},
        .unsupported => try player.note("not interpreted yet: {t}", .{cue.verb}),
    }
}
