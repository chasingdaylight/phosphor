//! The operator dials, two columns of four. A show gives a column a command,
//! an object, and a scale; the operator can choose for each dial.
const std = @import("std");
const act = @import("../Action.zig");
const attitude = @import("../attitude.zig");
const names = @import("../names.zig");
const physical = @import("../../constants/physical.zig");
const usual = @import("../../constants/dials.zig");
const vec = @import("../../render/vec.zig");
const value = @import("../value.zig");
const variables = @import("variable.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");

const Dials = @This();

pub const Variable = variables.Variable;

/// Kept by name, with the file that knows it, since the object may come later
/// or go.
pub const Object = struct { name: []const u8, scope: u32 };

pub const Dial = struct {
    variable: Variable = .none,
    /// Null for the observer.
    object: ?Object = null,
    /// Uses the scale of its column.
    scaled: bool = true,
    /// Clockwise turns from home, for the picture.
    angle: f64 = 0,
};

/// It is a guess that they start turned on, with the attitude and its rate as
/// most shows have them.
on: bool = true,
dials: [usual.count]Dial = blk: {
    var dials: [usual.count]Dial = @splat(.{});
    for ([_][]const []const u8{ &.{ "attitude", "inertial" }, &.{ "attitude", "inertial", "rate" } }, 0..) |command, column| {
        for (dials[column * usual.rows ..][0..usual.rows], variables.ofCommand(command).?) |*dial, variable| dial.variable = variable;
    }
    break :blk dials;
},
/// Per column, in units per turn: degrees, light years, days, or percent.
/// That `scale` means this is a guess.
scales: [usual.columns]?f64 = @splat(null),

/// Carries out a `dials` command. Without a command, it keeps the previous
/// one; without an object, it is about the observer.
pub fn apply(player: *Player, change: act.Dials) error{OutOfMemory}!void {
    const dials = &player.devices.dials;
    const it = switch (change) {
        .on => {
            dials.on = true;
            return;
        },
        .off => {
            dials.on = false;
            return;
        },
        .column => |it| it,
    };
    if (it.number < 1 or it.number > usual.columns) return player.note("dials: there is no column {d}", .{it.number});
    const column = dials.dials[(it.number - 1) * usual.rows ..][0..usual.rows];
    if (it.command.len > 0 and std.ascii.startsWithIgnoreCase("scale", it.command[0])) {
        const scale = if (it.command.len > 1) value.number(it.command[1]) else null;
        dials.scales[it.number - 1] = scale orelse return player.note("dials {d} scale: a number is missing", .{it.number});
        for (column) |*dial| dial.scaled = true;
        return;
    }
    const wanted: ?variables.Column = if (it.command.len == 0) null else variables.ofCommand(it.command) orelse
        return player.note("dials {d}: a dial cannot turn {s}", .{ it.number, try std.mem.join(player.arena, " ", it.command) });
    const object: ?Object = if (it.object) |name| blk: {
        // Creates objects that need no declaration.
        _ = try names.object(player, name);
        break :blk .{ .name = try player.arena.dupe(u8, name), .scope = player.scope };
    } else null;
    for (column, 0..) |*dial, row| {
        dial.* = .{ .variable = if (wanted) |turned| turned[row] else dial.variable, .object = object };
    }
}

/// Sets one dial, as chosen by the operator.
pub fn choose(dials: *Dials, index: usize, variable: Variable, object: ?Object) void {
    dials.dials[index] = .{ .variable = variable, .object = object, .scaled = false };
}

pub fn home(dials: *Dials) void {
    for (&dials.dials) |*dial| dial.angle = 0;
}

/// Whether the observer, or else an object, has this variable.
pub fn fits(variable: Variable, observer: bool) bool {
    const info = variable.info() orelse return true;
    return switch (info.of) {
        .any => true,
        .observer => observer,
        .object => !observer,
    };
}

/// What a dial turns now.
const Target = struct {
    body: u32,
    info: variables.Info,

    fn read(target: Target, stage: *const Stage) f64 {
        const now = stage.bodies.items[target.body].values.get(target.info.prop);
        return if (target.info.polar) polar(now)[target.info.axis] else now[target.info.axis];
    }

    fn move(target: Target, stage: *Stage, by: f64) error{OutOfMemory}!void {
        const info = target.info;
        const now = stage.bodies.items[target.body].values.get(info.prop);
        var way: [3]f64 = if (info.whole) @splat(by) else @splat(0);
        way[info.axis] = by;
        if (info.polar) {
            var goal = polar(now);
            goal[info.axis] += by;
            goal[1] = std.math.clamp(goal[1], -90, 90);
            goal[2] = @max(goal[2], 0);
            way = vec.sub(attitude.away(goal[0], goal[1], goal[2]), now);
        }
        for (now, way) |was, step| if (!std.math.isFinite(was + step)) return;
        try stage.change(.{ .nudge = .{ .body = target.body, .prop = info.prop, .by = way } });
    }
};

fn polar(place: vec.Vec) [3]f64 {
    const way = attitude.toward(place) orelse .{ 0, 0 };
    return .{ way[0], way[1], vec.length(place) };
}

fn targetOf(dials: *const Dials, stage: *const Stage, index: usize) ?Target {
    const dial = dials.dials[index];
    const info = dial.variable.info() orelse return null;
    // Only the observer has the date and the like.
    const body = if (info.of == .observer) Stage.observer else if (dial.object) |it| stage.findIn(it.name, it.scope) orelse return null else Stage.observer;
    return if (fits(dial.variable, body == Stage.observer)) .{ .body = body, .info = info } else null;
}

/// In degrees, light years, days, or percent.
pub fn read(dials: *const Dials, stage: *const Stage, index: usize) ?f64 {
    return (dials.targetOf(stage, index) orelse return null).read(stage);
}

/// How much one turn changes now. Keep it constant while a dial is held, so
/// that turning back undoes it.
pub fn perTurn(dials: *const Dials, stage: *const Stage, index: usize) f64 {
    const target = dials.targetOf(stage, index) orelse return 0;
    if (dials.dials[index].scaled) if (dials.scales[index / usual.rows]) |scale| return scale;
    const values = &stage.bodies.items[target.body].values;
    return switch (target.info.unit) {
        .hours, .degrees => usual.angle,
        .hours_rate, .degrees_rate => usual.angle_rate,
        .distance => blk: {
            const away = vec.length(values.get(.position)) + @abs(values.get(.backaway)[0]);
            const there: f64 = if (away > 0) away else if (target.body == Stage.observer) usual.distance * physical.astronomical_unit / physical.light_year else usual.distance;
            break :blk switch (target.info.prop) {
                .position_rate, .slide_rate => @max(vec.length(values.get(target.info.prop)), there * usual.speed_share),
                else => there * usual.distance_share,
            };
        },
        .percent => usual.percent,
        .date => usual.days,
        .days_rate => usual.days_per_second,
        .number => switch (target.info.prop) {
            .diurnal => usual.diurnal,
            .frame, .animate => usual.frames,
            .scale => blk: {
                const now = @abs(target.read(stage));
                break :blk if (now > 0) now else @as(f64, 1);
            },
            else => usual.parameter,
        },
    };
}

/// Turns a dial clockwise, shifting its value whatever a show is doing with
/// it. False if the dial has nothing to turn.
pub fn turn(dials: *Dials, stage: *Stage, index: usize, turns: f64, per_turn: f64) error{OutOfMemory}!bool {
    if (!dials.on or turns == 0) return false;
    const target = dials.targetOf(stage, index) orelse return false;
    dials.dials[index].angle = @mod(dials.dials[index].angle + turns, 1);
    try target.move(stage, turns * per_turn);
    return true;
}

/// Shifts the value of a dial to `wanted`, even if the dials are off. False
/// if it has none.
pub fn set(dials: *const Dials, stage: *Stage, index: usize, wanted: f64) error{OutOfMemory}!bool {
    const target = dials.targetOf(stage, index) orelse return false;
    const way = wanted - target.read(stage);
    try target.move(stage, switch (target.info.unit) {
        .hours, .degrees => value.wrapped(way),
        else => way,
    });
    return true;
}
