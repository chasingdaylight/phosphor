//! Carries out the commands of show files and those typed live.
const std = @import("std");
const attitude = @import("attitude.zig");
const buttons = @import("buttons.zig");
const physical = @import("../constants/physical.zig");
const dome_text = @import("dome_text.zig");
const names = @import("names.zig");
const report = @import("report.zig");
const room_buttons = @import("room_buttons.zig");
const star_report = @import("star_report.zig");
const Dials = @import("dials/Dials.zig");
const Player = @import("Player.zig");
const Script = @import("Script.zig");
const Stage = @import("Stage.zig");

/// Greenwich mean sidereal time in degrees.
fn siderealDegrees(jed: f64) f64 {
    return @mod(physical.sidereal_at_j2000 + physical.sidereal_per_day * (jed - physical.j2000), 360);
}

/// Carries out one command of the show file with number `index`.
pub fn apply(player: *Player, index: usize, cue: Script.Cue) error{OutOfMemory}!void {
    const stage = &player.stage;
    const runner = player.runners.items[index];
    const until: ?f64 = if (cue.until) |time| runner.stageTime(time) else null;
    player.scope = @intCast(index);
    if (until) |end| player.runners.items[index].last_change_end = @max(runner.last_change_end, end);
    switch (cue.action) {
        .declare => |it| try names.declare(player, it.name, it.global),
        .picture => |it| {
            const body = try names.object(player, it.name) orelse return;
            const shape = switch (try player.shapeOf(it.path, runner.where, runner.system)) {
                .known => |known| known,
                .later => |number| {
                    return stage.change(.{ .awaited = .{ .body = body, .number = number } });
                },
            };
            if (shape == null and !runner.system) try player.note("file not found: {s}", .{it.path});
            try stage.change(.{ .shape = .{ .body = body, .shape = shape } });
        },
        .ibid => |it| {
            const body = try names.object(player, it.name) orelse return;
            const source = try names.object(player, it.other) orelse return;
            try stage.change(.{ .ibid = .{ .body = body, .other = source } });
        },
        .undefine => |name| if (try names.object(player, name)) |body| {
            try stage.change(.{ .shape = .{ .body = body, .shape = null } });
        },
        .set => |it| {
            const body = try names.actor(player, it.target) orelse return;
            if (runner.tour_number != 0 and it.prop == .position) {
                return stage.change(.{ .tour = .{ .body = body, .tour = runner.tour_number, .value = it.value, .relative = it.relative, .until = until } });
            }
            try stage.change(.{ .set = .{ .body = body, .prop = it.prop, .value = it.value, .relative = it.relative, .until = until } });
        },
        .terrestrial => |it| {
            const latitude = if (it.here) player.site.latitude else it.latitude;
            const longitude = if (it.here) player.site.longitude else it.longitude;
            const date = stage.date();
            const ra = @mod(siderealDegrees(date) + longitude, 360);
            try stage.change(.{ .set = .{ .body = Stage.observer, .prop = .attitude, .value = attitude.fromDate(.{ ra, latitude, it.heading }, date), .until = until } });
        },
        .celestial => |it| {
            const body = try names.actor(player, it.target) orelse return;
            const date = stage.date();
            var angles = it.value;
            // Added to the angles of the same kind. A guess.
            if (it.relative) for (&angles, attitude.toDate(stage.bodies.items[body].values.get(.attitude), date)) |*angle, base| {
                angle.* += base;
            };
            try stage.change(.{ .set = .{ .body = body, .prop = .attitude, .value = attitude.fromDate(angles, date), .until = until } });
        },
        .goto_object => |it| {
            const body = try names.actor(player, it.target) orelse return;
            const goal = try names.goalOf(player, it.name) orelse return player.note("goto object: {s}", .{it.name});
            try stage.change(.{ .go = .{ .body = body, .goal = goal, .until = until, .tour = runner.tour_number } });
        },
        .goto_star => |it| {
            const body = try names.actor(player, it.target) orelse return;
            const goal = try names.starBy(player, it.star) orelse return;
            try stage.change(.{ .go = .{ .body = body, .goal = goal, .until = until, .tour = runner.tour_number } });
        },
        .turn => |it| if (try names.actor(player, it.target)) |body| {
            try stage.change(.{ .turn = .{ .body = body, .by = it.by, .until = until } });
        },
        .slide => |it| if (try names.actor(player, it.target)) |body| {
            try stage.change(.{ .slide = .{ .body = body, .by = it.by, .until = until, .tour = runner.tour_number } });
        },
        .goto_stop => |target| if (try names.actor(player, target)) |body| {
            try stage.change(.{ .stop = .{ .body = body, .what = .motion, .until = until } });
        },
        .attitude_stop => |target| if (try names.actor(player, target)) |body| {
            try stage.change(.{ .stop = .{ .body = body, .what = .spin, .until = until } });
        },
        .face => |it| {
            const body = try names.actor(player, it.target) orelse return;
            try stage.change(.{ .face = .{ .body = body, .facing = .{
                .goal = switch (it.goal) {
                    .observer => .{ .body = Stage.observer },
                    .object => |name| .{ .body = try names.goalOf(player, name) orelse return player.note("face object: {s}", .{name}) },
                    .star => |star| .{ .body = try names.starBy(player, star) orelse return },
                    .point => |point| .{ .point = point },
                    .attitude => |angles| .{ .attitude = angles },
                },
                .roll = it.roll,
                .end = until orelse stage.now,
            } } });
        },
        .face_stop => |target| if (try names.actor(player, target)) |body| {
            try stage.change(.{ .face_stop = body });
        },
        .characters => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .shape = .{ .body = body, .shape = try names.textShape(player.arena, it.text) } });
        },
        .blink => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .blink = .{ .body = body, .group = it.group } });
        },
        .blink_group => |it| try stage.change(.{ .blink_group = .{ .group = it.group, .blink = .{ .period = it.period, .on = it.on, .offset = it.offset } } }),
        .init_bodies => try stage.change(.init_bodies),
        .body => |it| if (try names.skyBodyOf(player, it.name)) |body| {
            try stage.change(.{ .rendering = .{ .body = body, .rendering = it.rendering } });
        },
        .trail => |it| if (try names.skyBodyOf(player, it.name)) |body| {
            try stage.change(.{ .trail = .{ .body = body, .on = it.on } });
        },
        .initialize => |it| try stage.change(.{ .initialize = .{ .definitions = it.definitions, .memberships = it.memberships } }),
        .draw => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .draw = .{ .body = body, .frame = it.frame } });
        },
        .erase => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .draw = .{ .body = body, .frame = null } });
        },
        .erase_all => try stage.change(.erase_all),
        .member_add => |it| {
            const parent = try names.object(player, it.name) orelse return;
            const child = try names.object(player, it.other) orelse return;
            if (parent != child) try stage.change(.{ .member_add = .{ .parent = parent, .child = child } });
        },
        .member_remove => |it| {
            const parent = try names.object(player, it.name) orelse return;
            const child = try names.object(player, it.other) orelse return;
            try stage.change(.{ .member_remove = .{ .parent = parent, .child = child } });
        },
        .member_none => |name| if (try names.object(player, name)) |body| {
            try stage.change(.{ .member_none = body });
        },
        .focus => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .focus = .{ .body = body, .level = it.level } });
        },
        .sharp => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .sharp = .{ .body = body, .on = it.on } });
        },
        .passes => |it| if (try names.object(player, it.name)) |body| {
            try stage.change(.{ .passes = .{ .body = body, .count = it.count } });
        },
        .save => |target| if (try names.actor(player, target)) |body| {
            try stage.change(.{ .save = body });
        },
        .reset => |target| if (target) |name| {
            if (try names.object(player, name)) |body| try stage.change(.{ .reset = body });
        } else {
            try stage.change(.reset_all);
            player.devices.dials.home();
            if (player.journal) |journal| journal.reset = true;
        },
        .directory => |directory| player.runners.items[index].where.directory = directory,
        .play => |it| {
            player.starter = if (index == Player.live) null else @intCast(index);
            defer player.starter = null;
            if (!try player.play(it.path, runner.where, it.clock * runner.rate)) try player.note("show not found: {s}", .{it.path});
        },
        .include => |name| try player.note("include not read: {s}", .{name}),
        .message => |it| try player.showText(it.text, it.dome),
        .report => |it| {
            const body = try names.actor(player, it.target) orelse return;
            try player.showText(try report.text(player, it.what, body, it.unit), it.dome);
        },
        .star_report => |it| {
            const name = std.mem.trimEnd(u8, try player.arena.print("{s} {s}", .{ it.star[0], it.star[1] }), " ");
            const star = (try player.library.starTable()).find(name) orelse return player.note("unknown star: {s}", .{name});
            try player.showText(try star_report.text(player.arena, try player.library.starTable(), it.what, name, star), it.dome);
        },
        .clear => |slot| if (slot) |number| try dome_text.clear(stage, number),
        .buttons => |change| try buttons.program(player, change, runner.where),
        .dials => |change| try Dials.apply(player, change),
        .beam => |on| try stage.change(.{ .beam = on }),
        .lens_cover => |open| try stage.change(.{ .cover = if (open) .open else .closed }),
        .lights => |it| try room_buttons.applyLights(player, it),
        .audio => try player.note("Phosphor has no sound yet; audio commands do nothing", .{}),
        .disc => |it| {
            const disc = player.devices.discs.getPtr(it.which);
            disc.apply(it.change);
            if (it.change == .status) try player.addMessage(.message, try disc.text(player.arena, it.which));
        },
        .output => |change| player.devices.output = switch (change) {
            .stop => null,
            .run => |it| .{ .from = it.seconds orelse 0, .continuous = it.continuous, .began = stage.now },
        },
        .date_now => try setDate(stage, try player.wallDate(null), until),
        .date_today => |hours| try setDate(stage, try player.wallDate(hours), until),
        .date_step => |it| {
            const every = it.every orelse
                return stage.change(.{ .set = .{ .body = Stage.observer, .prop = .date, .value = .{ it.days, 0, 0 }, .relative = true, .until = until } });
            try stage.change(.{ .set = .{ .body = Stage.observer, .prop = .date_rate, .value = .{ 0, 0, 0 } } });
            if (it.days != 0) try stage.change(.{ .date_step = .{ .days = it.days, .every = every } });
        },
        .synchronize => |it| switch (it) {
            .mode => |mode| player.code.mode = mode,
            .at => |at| {
                // Live commands never wait.
                if (!at.wait or index == Player.live) return player.code.set(at.code, stage.now);
                const left = player.code.wait(at.code, stage.now);
                if (left <= 0) return;
                player.runners.items[index].delay(stage.now, left);
                try player.addMessage(.message, try player.arena.print("{s} waits {d:.1} s for time code {f}", .{ runner.name, left, report.fmtTime(at.code) }));
            },
        },
        // That the time counts from now is a guess.
        .advance => |it| player.runFast(stage.now + it.seconds / runner.rate, it.hold),
        .showtime => |it| {
            const goal = runner.stageTime(it.seconds);
            if (goal < stage.now) return player.addMessage(.message, try player.arena.print("the show time is past {f} already", .{report.fmtTime(it.seconds)}));
            player.runFast(goal, it.hold);
        },
        .most_advance => |seconds| player.max_advance = seconds,
        .update => |milliseconds| player.update = milliseconds,
        .target => |name| player.devices.target = name,
        .main => try player.becomeMain(index),
        .pause => |seconds| player.pauseFor(seconds),
        .@"continue" => player.resumeShow(),
        .stop => try player.stopFiles(index),
        .tour_begin => {
            player.tour_count += 1;
            player.runners.items[index].tour_number = player.tour_count;
        },
        .tour_end => player.runners.items[index].tour_number = 0,
        .end => player.runners.items[index].finish(),
        .depth, .ignored => {},
    }
}

fn setDate(stage: *Stage, date: f64, until: ?f64) error{OutOfMemory}!void {
    try stage.change(.{ .set = .{ .body = Stage.observer, .prop = .date, .value = .{ date, 0, 0 }, .until = until } });
}
