//! One thing that comes into a player from outside: what the operator does,
//! what the settings change, and what the player reads from the clock and
//! the files. `Journal.zig` keeps them, and `perform` does one again.
const std = @import("std");
const ShapeReader = @import("ShapeReader.zig");
const Dials = @import("dials/Dials.zig");
const Library = @import("Library.zig");
const parser = @import("parse.zig");
const Player = @import("Player.zig");
const Room = @import("room_buttons.zig").Room;
const Shape = @import("Stage.zig").Shape;
const Sky = @import("../sky/Sky.zig");
const System = @import("system_buttons.zig").System;

pub const Error = parser.Error || error{OutOfMemory};

pub const Input = union(enum) {
    /// A typed line.
    command: []const u8,
    play: struct { name: []const u8, where: Library.Where, rate: f64 = 1 },
    /// A show from its text, which must stay.
    text: struct { name: []const u8, bytes: []const u8 },
    /// The folder for names in typed lines, looked for before it is kept.
    enter: []const u8,
    /// That folder, once found.
    directory: []const u8,
    /// A button of the button box.
    press: u8,
    system: System,
    room: struct { button: Room, taper: f64 },
    level: enum { previous, next },
    turn: struct { index: usize, turns: f64, per_turn: f64 },
    /// A dial value that was typed.
    set: struct { index: usize, value: f64 },
    choose: struct { index: usize, variable: Dials.Variable, object: ?Dials.Object },
    dials_on: bool,
    /// The operator holds the show where the later inputs were discarded.
    stand,
    say: struct { problem: bool, text: []const u8 },

    // The settings.
    pictures_per_second: f64,
    taper: f64,
    /// Of the time code.
    speed: f64,
    sky: *const Sky,
    site: Player.Site,

    // What the player read; `perform` leaves them to the player.
    /// The Julian date for `date now` or `date today`.
    date: f64,
    shape: ShapeReader.Answer,
    script: Player.Loaded,
    remarks: Remarks,
    /// A shape that was read in the background.
    arrival: struct { number: u32, shape: ?*const Shape, name: []const u8 },

    pub const Remarks = struct {
        texts: []const []const u8,
        /// How many messages there were, and the stage time.
        messages: usize,
        now: f64,
    };
};

/// The operator holds the show.
pub fn holdShow(player: *Player) void {
    if (!player.waitsForOperator()) player.pauseFor(null);
}

/// The input with copies of the texts that may not stay.
pub fn withOwnedCopies(arena: std.mem.Allocator, input: Input) error{OutOfMemory}!Input {
    return switch (input) {
        .command => |line| .{ .command = try arena.dupe(u8, line) },
        .play => |it| .{ .play = .{ .name = try arena.dupe(u8, it.name), .where = .{ .directory = try arena.dupe(u8, it.where.directory), .real_folder = try arena.dupe(u8, it.where.real_folder) }, .rate = it.rate } },
        .say => |it| .{ .say = .{ .problem = it.problem, .text = try arena.dupe(u8, it.text) } },
        .sky => |sky| blk: {
            const copy = try arena.create(Sky);
            copy.* = sky.*;
            break :blk .{ .sky = copy };
        },
        else => input,
    };
}

/// Does it to the player. False if it had no effect: a show or folder not
/// found, or a dial with nothing to turn.
pub fn perform(player: *Player, input: Input) Error!bool {
    const dials = &player.devices.dials;
    switch (input) {
        .command => |line| try player.command(line),
        .play => |it| return player.play(it.name, it.where, it.rate),
        .text => |it| try player.playText(it.name, it.bytes),
        .enter => |name| return player.changeDirectory(name),
        .directory => |directory| player.runners.items[Player.live].where.directory = directory,
        .press => |number| try player.press(number),
        .system => |button| try button.press(player),
        .room => |it| try it.button.press(player, it.taper),
        .level => |direction| switch (direction) {
            .previous => player.box.previousLevel(),
            .next => player.box.nextLevel(),
        },
        .turn => |it| return dials.turn(&player.stage, it.index, it.turns, it.per_turn),
        .set => |it| return dials.set(&player.stage, it.index, it.value),
        .choose => |it| dials.choose(it.index, it.variable, it.object),
        .dials_on => |on| dials.on = on,
        .stand => holdShow(player),
        .say => |it| try player.addMessage(if (it.problem) .problem else .message, it.text),
        .pictures_per_second => |rate| player.setPicturesPerSecond(rate),
        .taper => |seconds| player.taper = seconds,
        .speed => |speed| player.code.setSpeed(speed, player.stage.now),
        .sky => |sky| try player.stage.change(.{ .sky = sky.* }),
        .site => |site| player.updateLocation(site),
        .remarks => |it| for (it.texts) |words| try player.note("{s}", .{words}),
        .arrival => |it| return player.receiveShape(it.number, it.shape, it.name),
        .date, .shape, .script => return false,
    }
    return true;
}
