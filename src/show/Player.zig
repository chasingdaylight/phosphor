//! Runs show files on a stage. Each has its own clock; their commands are
//! applied in time order.
const std = @import("std");
const act = @import("Action.zig");
const Ahead = @import("Ahead.zig");
const buttons = @import("buttons.zig");
const dome_text = @import("dome_text.zig");
const lex = @import("lex.zig");
const names = @import("names.zig");
const pace = @import("pace.zig");
const shows = @import("compiled/load.zig");
const parser = @import("parse.zig");
const system_shows = @import("system_shows.zig");
const apply = @import("apply.zig").apply;
const ButtonBox = @import("ButtonBox.zig");
const Devices = @import("Devices.zig");
const Library = @import("Library.zig");
const Moment = @import("../site/Moment.zig");
const Zone = @import("../site/time_zone.zig").Zone;
const Runner = @import("Runner.zig");
const Script = @import("Script.zig");
const Stage = @import("Stage.zig");
const TimeCode = @import("TimeCode.zig");
const Theater = @import("../theater/Settings.zig");
const usual = @import("../constants/theater.zig").usual;

const Player = @This();

pub const Site = struct { latitude: f64, longitude: f64, zone: Zone = .computer };

/// A line for the operator.
pub const Message = struct {
    kind: enum { message, problem },
    /// Stage time.
    time: f64,
    text: []const u8,
};

/// The runner of live commands: no file, stage time as clock.
pub const live = 0;

arena: std.mem.Allocator,
stage: Stage,
library: *Library,
site: Site,
runners: std.ArrayList(Runner) = .empty,
/// What could not be done, and how often.
notes: std.array_hash_map.String(usize) = .empty,
messages: std.ArrayList(Message) = .empty,
box: ButtonBox = .{},
/// Whether `pause` holds the show; must be false without an operator.
holds: bool = false,
paused: bool = false,
/// Operator time: runs on during a pause, and no faster when the show is run
/// fast.
time: f64 = 0,
/// Seconds left of a pause that ends by itself.
nap: ?f64 = null,
rush: ?pace.Rush = null,
/// Counts changes of pace.
turns: u32 = 0,
/// Milliseconds between two pictures.
update: f64 = std.time.ms_per_s / @as(f64, usual.render_fps),
/// The most show time, in seconds, that one picture may skip. The default is
/// a guess.
most_advance: f64 = 1,
code: TimeCode = .{},
/// Seconds in which the flash of the strobe fades.
taper: f64 = usual.taper,
devices: Devices = .{},
/// The clock for `date now`: that of the system, or one that read this at
/// show time 0.
wall: union(enum) { system, show: Moment } = .system,
/// Reads shapes in the background; if null, the show waits for them.
ahead: ?*Ahead = null,
/// How many tours have begun.
tours: u32 = 0,
/// The number of the file whose own objects are found first.
scope: u32 = live,

pub const advance = pace.advance;
pub const runFast = pace.runFast;
pub const speedOf = pace.speedOf;
pub const pauseFor = pace.pauseFor;
pub const goOn = pace.goOn;
pub const press = buttons.press;
pub const known = names.known;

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

pub fn note(player: *Player, comptime format: []const u8, args: anytype) error{OutOfMemory}!void {
    const key = try player.arena.print(format, args);
    const slot = try player.notes.getOrPutValue(player.arena, key, 0);
    slot.value_ptr.* += 1;
    if (slot.value_ptr.* == 1) try player.say(.problem, key);
}

pub fn say(player: *Player, kind: @FieldType(Message, "kind"), words: []const u8) error{OutOfMemory}!void {
    try player.messages.append(player.arena, .{ .kind = kind, .time = player.stage.now, .text = words });
}

/// To the operator or, with a slot, to the audience.
pub fn tell(player: *Player, words: []const u8, dome: ?u8) error{OutOfMemory}!void {
    if (dome) |slot| return dome_text.put(&player.stage, player.library.text_font, slot, words);
    try player.say(.message, words);
}

pub fn wallClock(player: *const Player) Moment {
    return switch (player.wall) {
        .system => .now(player.library.io, player.site.zone),
        .show => |moment| moment.later(player.stage.now),
    };
}

/// What the theater settings say about shows.
pub fn heed(player: *Player, settings: *const Theater) void {
    player.setPicturesPerSecond(settings.render_fps);
    player.code.speed = settings.syncSpeed();
    player.taper = settings.taper;
}

/// The rate until a show or a command sets another one.
pub fn setPicturesPerSecond(player: *Player, rate: f64) void {
    player.update = std.time.ms_per_s / rate;
}

/// The number of show files still running.
pub fn playing(player: *const Player) usize {
    var running: usize = 0;
    for (player.runners.items) |runner| running += @intFromBool(!runner.done());
    return running;
}

/// Call after the library or the site has moved.
pub fn resettle(player: *Player, site: Site) void {
    player.site = site;
    player.runners.items[live].where.beside = player.library.root;
}

/// Changes the folder for names in live commands. False if it does not exist.
pub fn enter(player: *Player, name: []const u8) error{OutOfMemory}!bool {
    const where = &player.runners.items[live].where;
    where.directory = try player.library.enter(name, where.*) orelse return false;
    return true;
}

/// Where names in live commands are looked for.
pub fn whereLive(player: *const Player) Library.Where {
    return player.runners.items[live].where;
}

/// Carries out a line typed by the operator, now.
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
    try apply(player, live, .{ .time = now, .until = until, .verb = parsed.verb, .action = parsed.action, .line = 0 });
    try player.hear();
}

/// Ends all playing show files except the one that asks. What they drew
/// stays, and what they set in motion goes on.
pub fn stopFiles(player: *Player, by: usize) error{OutOfMemory}!void {
    var count: usize = 0;
    for (player.runners.items, 0..) |*each, i| {
        if (i == by or each.done()) continue;
        each.finish();
        count += 1;
    }
    player.goOn();
    if (by != live) return;
    try player.say(.message, if (count == 0)
        "no show file is playing"
    else
        try player.arena.print("{d} show file{s} stopped; the global objects stay until reset", .{ count, if (count == 1) "" else "s" }));
}

/// There is only one main file: a new one ends the old.
pub fn becomeMain(player: *Player, index: usize) error{OutOfMemory}!void {
    for (player.runners.items, 0..) |*each, i| {
        if (i == index or !each.main or each.done()) continue;
        each.finish();
        try player.say(.message, try player.arena.print("{s} ended: another main file has begun", .{each.name}));
    }
    player.runners.items[index].main = true;
}

/// How many refused lines of a show are reported one by one.
const most_refused = 5;

const Includes = struct {
    library: *Library,
    where: Library.Where,

    fn read(context: *anyopaque, _: std.mem.Allocator, name: []const u8) error{OutOfMemory}!?[]const u8 {
        const includes: *Includes = @ptrCast(@alignCast(context));
        const found = try includes.library.include(name, includes.where) orelse return null;
        return found.bytes;
    }
};

/// Starts a show file now, from its text, its compiled file, or both. False
/// if not found or neither can be read.
pub fn play(player: *Player, name: []const u8, where: Library.Where, rate: f64) error{OutOfMemory}!bool {
    const found = try player.library.show(name, where) orelse {
        const text = system_shows.find(name) orelse return false;
        try player.playText(name, text);
        player.runners.items[player.runners.items.len - 1].system = true;
        return true;
    };
    const beside: Library.Where = .{ .directory = where.directory, .beside = found.beside() };
    const script = try player.scriptOf(found, beside) orelse return false;
    try player.hear();
    for (script.problems, 0..) |problem, i| {
        if (i == most_refused) {
            try player.note("{s}: {d} more lines are refused; the editor lists them", .{ name, script.problems.len - i });
            break;
        }
        const file = if (problem.file.len > 0) problem.file else name;
        try player.note("{s}, line {d}: {s}", .{ file, problem.line, problem.words });
    }
    try player.begin(name, script);
    try player.runners.append(player.arena, .{
        .name = try player.arena.dupe(u8, name),
        .script = script,
        .start = player.stage.now,
        .rate = if (rate > 0) rate else 1,
        .where = beside,
    });
    try player.readAhead(script, beside);
    return true;
}

/// Queues the shapes that a show will ask for.
fn readAhead(player: *Player, script: Script, from: Library.Where) error{OutOfMemory}!void {
    const ahead = player.ahead orelse return;
    var where = from;
    for (script.cues) |cue| switch (cue.action) {
        .directory => |directory| where.directory = directory,
        .picture => |it| _ = try ahead.ask(it.path, where, false),
        else => {},
    };
}

/// Null if neither the text nor the compiled file can be read. `where` is for
/// includes.
pub fn scriptOf(player: *Player, found: Library.Pair, where: Library.Where) error{OutOfMemory}!?Script {
    var includes: Includes = .{ .library = player.library, .where = where };
    const joined = try shows.load(player.arena, .{
        .name = found.name(),
        .text = found.text,
        .compiled = found.compiled,
        .edited = found.edited,
        .source = .{ .context = &includes, .read = Includes.read },
        .known = player.known(),
    }) orelse return null;
    try player.library.remark(joined.said);
    return joined.script;
}

/// Passes on the remarks of the library on the files it read.
pub fn hear(player: *Player) error{OutOfMemory}!void {
    const said = player.library.remarks.items;
    for (said) |words| try player.note("{s}", .{words});
    player.library.remarks.clearRetainingCapacity();
}

/// The show is paused until the operator goes on.
pub fn stands(player: *const Player) bool {
    return player.paused and player.nap == null;
}

/// Called before a show; does nothing if another is playing.
fn begin(player: *Player, name: []const u8, script: Script) error{OutOfMemory}!void {
    if (player.playing() > 0) return;
    player.code.known = null;
    var beam = player.stage.beam_on;
    var cover = player.stage.cover.wanted == .open;
    for (script.cues) |cue| switch (cue.action) {
        .beam => |on| beam = beam or on,
        .lens_cover => |open| cover = cover or open,
        // That show may turn them on.
        .play => return,
        else => {},
    };
    if (!beam) try player.say(.message, try player.arena.print("{s} plays with the beam off: projector beam on", .{name}));
    if (!cover) try player.say(.message, try player.arena.print("{s} plays behind the lens cover: projector lenscover open", .{name}));
}

/// Starts a show without includes now. `bytes` must stay.
pub fn playText(player: *Player, name: []const u8, bytes: []const u8) error{OutOfMemory}!void {
    const script = Script.parse(player.arena, bytes, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.IsBinary => return,
    };
    try player.runners.append(player.arena, .{
        .name = name,
        .script = script,
        .start = player.stage.now,
        .rate = 1,
        .where = player.whereLive(),
    });
}

pub fn finished(player: *const Player) bool {
    if (player.rush != null or player.nap != null) return false;
    for (player.runners.items) |runner| {
        if (!runner.done()) return false;
    }
    return !player.stage.busy();
}
