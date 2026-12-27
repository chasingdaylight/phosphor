//! Carries out the commands of show files, and those typed live.
const std = @import("std");
const Ahead = @import("Ahead.zig");
const attitude = @import("attitude.zig");
const buttons = @import("buttons.zig");
const physical = @import("../constants/physical.zig");
const dome_text = @import("dome_text.zig");
const names = @import("names.zig");
const report = @import("report.zig");
const star_report = @import("star_report.zig");
const Dials = @import("dials/Dials.zig");
const Player = @import("Player.zig");
const Script = @import("Script.zig");
const Stage = @import("Stage.zig");

/// Greenwich mean sidereal time in degrees.
fn siderealDegrees(jed: f64) f64 {
    return @mod(physical.sidereal_at_j2000 + physical.sidereal_per_day * (jed - physical.j2000), 360);
}

/// Carries out one command of the show file with that number.
pub fn apply(player: *Player, index: usize, cue: Script.Cue) error{OutOfMemory}!void {
    const stage = &player.stage;
    const runner = player.runners.items[index];
    const until: ?f64 = if (cue.until) |time| runner.stageTime(time) else null;
    player.scope = @intCast(index);
    if (until) |end| player.runners.items[index].settled = @max(runner.settled, end);
    switch (cue.action) {
        .declare => |it| try names.declare(player, it.name, it.global),
        .picture => |it| {
            const body = try names.object(player, it.name) orelse return;
            const reader = if (runner.system) null else player.ahead;
            const answer: Ahead.Answer = if (reader) |ahead| try ahead.ask(it.path, runner.where, true) else .{ .known = try player.library.shape(it.path, runner.where) };
            const shape = switch (answer) {
                .known => |known| known,
                .later => |number| {
                    stage.bodies.items[body].awaited = number;
                    return;
                },
            };
            if (shape == null and !runner.system) try player.note("file not found: {s}", .{it.path});
            stage.bodies.items[body].give(shape);
        },
        .ibid => |it| {
            const body = try names.object(player, it.name) orelse return;
            const source = try names.object(player, it.other) orelse return;
            stage.bodies.items[body].shape = stage.bodies.items[source].shape;
            stage.bodies.items[body].awaited = stage.bodies.items[source].awaited;
        },
        .undefine => |name| if (try names.object(player, name)) |body| {
            stage.bodies.items[body].give(null);
        },
        .set => |it| {
            const body = try names.actor(player, it.target) orelse return;
            if (runner.touring != 0 and it.prop == .position) return stage.tourTo(body, runner.touring, it.value, it.relative, until);
            try stage.set(body, it.prop, it.value, it.relative, until);
        },
        .terrestrial => |it| {
            const latitude = if (it.here) player.site.latitude else it.latitude;
            const longitude = if (it.here) player.site.longitude else it.longitude;
            const date = stage.bodies.items[Stage.observer].values.get(.date)[0];
            const ra = @mod(siderealDegrees(date) + longitude, 360);
            try stage.set(Stage.observer, .attitude, attitude.fromDate(.{ ra, latitude, it.heading }, date), false, until);
        },
        .celestial => |it| {
            const body = try names.actor(player, it.target) orelse return;
            const date = stage.bodies.items[Stage.observer].values.get(.date)[0];
            var angles = it.value;
            // Added to the angles of the same kind. A guess.
            if (it.relative) for (&angles, attitude.toDate(stage.bodies.items[body].values.get(.attitude), date)) |*angle, base| {
                angle.* += base;
            };
            try stage.set(body, .attitude, attitude.fromDate(angles, date), false, until);
        },
        .goto_object => |it| {
            const body = try names.actor(player, it.target) orelse return;
            const goal = try names.goalOf(player, it.name) orelse return player.note("goto object: {s}", .{it.name});
            try stage.goTo(body, goal, until, runner.touring);
        },
        .goto_star => |it| {
            const body = try names.actor(player, it.target) orelse return;
            try stage.goTo(body, try names.starBy(player, it.star) orelse return, until, runner.touring);
        },
        .turn => |it| if (try names.actor(player, it.target)) |body| try stage.turn(body, it.by, until),
        .slide => |it| if (try names.actor(player, it.target)) |body| try stage.slide(body, it.by, until, runner.touring),
        .goto_stop => |target| if (try names.actor(player, target)) |body| {
            try stage.stop(body, &.{ .position_rate, .slide_rate }, until);
        },
        .attitude_stop => |target| if (try names.actor(player, target)) |body| {
            try stage.stop(body, &.{ .attitude_rate, .turn_rate }, until);
        },
        .face => |it| {
            const body = try names.actor(player, it.target) orelse return;
            stage.face(body, .{
                .goal = switch (it.goal) {
                    .observer => .{ .body = Stage.observer },
                    .object => |name| .{ .body = try names.goalOf(player, name) orelse return player.note("face object: {s}", .{name}) },
                    .star => |star| .{ .body = try names.starBy(player, star) orelse return },
                    .point => |point| .{ .point = point },
                    .attitude => |angles| .{ .attitude = angles },
                },
                .roll = it.roll,
                .end = until orelse stage.now,
            });
        },
        .face_stop => |target| if (try names.actor(player, target)) |body| {
            stage.bodies.items[body].facing = null;
        },
        .characters => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].give(try names.textShape(player.arena, it.text));
        },
        .blink => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].blink = it.group;
        },
        .blink_group => |it| try stage.blinks.put(player.arena, it.group, .{ .period = it.period, .on = it.on, .offset = it.offset }),
        .init_bodies => stage.initBodies(),
        .body => |it| if (try names.starOf(player, it.name)) |body| {
            const item = &stage.bodies.items[body];
            item.rendering = it.rendering;
            item.drawn = if (it.rendering == .off) null else .stellar;
        },
        .trail => |it| if (try names.starOf(player, it.name)) |body| {
            stage.bodies.items[body].trail = if (it.on) try .init(player.arena) else null;
        },
        .initialize => |it| stage.initialize(it.definitions, it.memberships),
        .draw => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].drawn = it.frame;
        },
        .erase => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].drawn = null;
        },
        .erase_all => for (stage.bodies.items) |*body| {
            body.drawn = null;
        },
        .member_add => |it| {
            const parent = try names.object(player, it.name) orelse return;
            const child = try names.object(player, it.other) orelse return;
            if (parent != child) try stage.addMember(parent, child);
        },
        .member_remove => |it| {
            const parent = try names.object(player, it.name) orelse return;
            const child = try names.object(player, it.other) orelse return;
            stage.removeMember(parent, child);
        },
        .member_none => |name| if (try names.object(player, name)) |body| {
            stage.bodies.items[body].members.clearRetainingCapacity();
        },
        .focus => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].focus = it.level;
        },
        .sharp => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].sharp = it.on;
        },
        .passes => |it| if (try names.object(player, it.name)) |body| {
            stage.bodies.items[body].passes = it.count;
        },
        .save => |target| if (try names.actor(player, target)) |body| {
            stage.bodies.items[body].saved = true;
        },
        .reset => |target| if (target) |name| {
            if (try names.object(player, name)) |body| stage.resetBody(body);
        } else {
            stage.resetAll();
            player.devices.dials.home();
        },
        .directory => |directory| player.runners.items[index].where.directory = directory,
        .play => |it| if (!try player.play(it.path, runner.where, it.clock * runner.rate)) {
            try player.note("show not found: {s}", .{it.path});
        },
        .include => |name| try player.note("include not read: {s}", .{name}),
        .message => |it| try player.tell(it.text, it.dome),
        .report => |it| {
            const body = try names.actor(player, it.target) orelse return;
            try player.tell(try report.text(player, it.what, body, it.unit), it.dome);
        },
        .star_report => |it| {
            const name = std.mem.trimEnd(u8, try player.arena.print("{s} {s}", .{ it.star[0], it.star[1] }), " ");
            const star = (try player.library.starTable()).find(name) orelse return player.note("unknown star: {s}", .{name});
            try player.tell(try star_report.text(player.arena, try player.library.starTable(), it.what, name, star), it.dome);
        },
        .clear => |slot| if (slot) |number| dome_text.clear(stage, number),
        .buttons => |change| try buttons.program(player, change, runner.where),
        .dials => |change| try Dials.apply(player, change),
        .beam => |on| stage.beam_on = on,
        .lens_cover => |open| stage.cover.wanted = if (open) .open else .closed,
        .disc => |it| {
            const disc = player.devices.discs.getPtr(it.which);
            disc.apply(it.change);
            if (it.change == .status) try player.say(.message, try disc.text(player.arena, it.which));
        },
        .output => |change| player.devices.output = switch (change) {
            .stop => null,
            .run => |it| .{ .from = it.seconds orelse 0, .continuous = it.continuous, .began = stage.now },
        },
        .date_now => try setDate(stage, player.wallClock().julianDate(), until),
        .date_today => |hours| try setDate(stage, player.wallClock().today(hours), until),
        .date_step => |it| {
            const every = it.every orelse
                return stage.set(Stage.observer, .date, .{ it.days, 0, 0 }, true, until);
            try stage.set(Stage.observer, .date_rate, .{ 0, 0, 0 }, false, null);
            if (it.days != 0) stage.date_step = .{ .days = it.days, .every = every, .next = stage.now + every };
        },
        .synchronize => |it| switch (it) {
            .mode => |mode| player.code.mode = mode,
            .at => |at| {
                // What is typed waits for nothing.
                if (!at.wait or index == Player.live) return player.code.set(at.code, stage.now);
                const left = player.code.wait(at.code, stage.now);
                if (left <= 0) return;
                player.runners.items[index].hold(stage.now, left);
                try player.say(.message, try player.arena.print("{s} waits {d:.1} s for time code {f}", .{ runner.name, left, report.fmtTime(at.code) }));
            },
        },
        // That the time is a span from now is a guess.
        .advance => |it| player.runFast(stage.now + it.seconds / runner.rate, it.hold),
        .showtime => |it| {
            const goal = runner.stageTime(it.seconds);
            if (goal < stage.now) return player.say(.message, try player.arena.print("the show time is past {f} already", .{report.fmtTime(it.seconds)}));
            player.runFast(goal, it.hold);
        },
        .most_advance => |seconds| player.most_advance = seconds,
        .update => |milliseconds| player.update = milliseconds,
        .target => |name| player.devices.target = name,
        .main => try player.becomeMain(index),
        .pause => |seconds| player.pauseFor(seconds),
        .@"continue" => player.goOn(),
        .stop => try player.stopFiles(index),
        .tour_begin => player.runners.items[index].touring = stage.newTour(),
        .tour_end => player.runners.items[index].touring = 0,
        .end => player.runners.items[index].finish(),
        .depth, .ignored => {},
    }
}

fn setDate(stage: *Stage, date: f64, until: ?f64) error{OutOfMemory}!void {
    try stage.set(Stage.observer, .date, .{ date, 0, 0 }, false, until);
}
