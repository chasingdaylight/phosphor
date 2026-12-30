//! The text of the `show` commands that report on the stage.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const act = @import("Action.zig");
const attitude_mod = @import("attitude.zig");
const calendar = @import("calendar.zig");
const paint = @import("paint.zig");
const value = @import("value.zig");
const vec = @import("../render/vec.zig");
const Player = @import("Player.zig");
const Stage = @import("Stage.zig");

const Error = error{OutOfMemory};

fn hours(degrees: f64) f64 {
    return value.hours(snapAngle(degrees));
}

/// Smaller than the last digit shown of an angle.
const no_angle = 5e-5;

/// Avoids a signed zero.
fn snapAngle(degrees: f64) f64 {
    return value.snapToZero(degrees, no_angle);
}

const Time = struct {
    seconds: f64,

    pub fn format(time: Time, out: *std.Io.Writer) std.Io.Writer.Error!void {
        const clamped = @max(time.seconds, 0);
        try out.print("{d}:{d:0>5.2}", .{ std.math.lossyCast(u64, clamped / 60), @mod(clamped, 60) });
    }
};

/// Minutes and seconds.
pub fn fmtTime(seconds: f64) Time {
    return .{ .seconds = seconds };
}

/// About the object `index`, if the report is about one. Lengths are in
/// `unit`, or light years if null.
pub fn text(player: *const Player, what: act.Report, index: u32, unit: ?[]const u8) Error![]const u8 {
    const arena = player.arena;
    const stage = &player.stage;
    const body = &stage.bodies.items[index];
    const name = nameOf(stage, index);
    const position = body.values.get(.position);
    const attitude = body.values.get(.attitude);
    const scale = body.values.get(.scale);
    const eye = stage.bodies.items[Stage.observer].values;
    const date = eye.get(.date)[0];
    const zenith = eye.get(.zenith);
    const size = if (unit) |it| value.unitSize(it).? else 1;
    const unit_name = unit orelse "ly";
    return switch (what) {
        .all => try all(player, index),
        .showtime => arena.print("show time {f}", .{fmtTime(stage.now)}),
        .date => arena.print("date {s}", .{try calendar.text(arena, date)}),
        .jed => arena.print("date {d:.5} JED", .{date}),
        .date_rate => if (stage.date_step) |step|
            arena.print("date step {d} days every {d} s", .{ step.days, step.every })
        else
            arena.print("date rate {d} days per second", .{eye.get(.date_rate)[0]}),
        .zenith => arena.print("zenith {d:.3} {d:.3} {d:.3}", .{ snapAngle(zenith[0]), snapAngle(zenith[1]), snapAngle(zenith[2]) }),
        .backaway => arena.print("backaway {d} {s}", .{ eye.get(.backaway)[0] / size, unit_name }),
        .cartesian => blk: {
            const point = vec.scale(position, 1 / size);
            break :blk arena.print("{s} cartesian {d} {d} {d} {s}", .{ name, point[0], point[1], point[2], unit_name });
        },
        .spherical => blk: {
            const ra_dec = attitude_mod.toRaDec(position) orelse .{ 0, 0 };
            break :blk arena.print("{s} spherical {d:.4}h {d:.4} {d} {s}", .{ name, hours(ra_dec[0]), snapAngle(ra_dec[1]), vec.length(position) / size, unit_name });
        },
        .resultant => blk: {
            const point = vec.scale(resultant(stage, index), 1 / size);
            break :blk arena.print("{s} resultant {d} {d} {d} {s}", .{ name, point[0], point[1], point[2], unit_name });
        },
        .inertial => arena.print("{s} inertial {d:.4}h {d:.4} {d:.4}", .{ name, hours(attitude[0]), snapAngle(attitude[1]), snapAngle(attitude[2]) }),
        .celestial => blk: {
            const angles = attitude_mod.toDate(attitude, date);
            break :blk arena.print("{s} celestial {d:.4}h {d:.4} {d:.4}", .{ name, hours(angles[0]), snapAngle(angles[1]), snapAngle(angles[2]) });
        },
        .brightness => arena.print("{s} brightness {d:.1}", .{ name, body.values.get(.brightness)[0] }),
        .scale => arena.print("{s} scale {d} {d} {d}", .{ name, scale[0], scale[1], scale[2] }),
        .definition => definition(arena, name, body),
        .memberships => blk: {
            var out: std.ArrayList(u8) = .empty;
            try out.print(arena, "{s} members:", .{name});
            for (body.members.items) |member| try out.print(arena, " {s}", .{stage.bodies.items[member].name});
            break :blk out.items;
        },
        .parent => blk: {
            var out: std.ArrayList(u8) = .empty;
            try out.print(arena, "{s} is a member of:", .{name});
            for (stage.bodies.items[1..]) |parent| {
                if (std.mem.findScalar(u32, parent.members.items, index) != null) try out.print(arena, " {s}", .{parent.name});
            }
            break :blk out.items;
        },
        .blink => blinks(arena, stage),
        .directory => blk: {
            const directory = player.whereLive().directory;
            break :blk arena.print("directory {s}", .{if (directory.len > 0) directory else "of the user files"});
        },
        .synchronize => if (player.code.at(stage.now)) |code|
            arena.print("time code {f}, {t}", .{ fmtTime(code), player.code.mode })
        else
            arena.print("no time code yet, {t}", .{player.code.mode}),
        .update => arena.print("update {d} ms, advance {d} s", .{ player.update, player.max_advance }),
        .bodies, .trails, .globals, .locals, .draw, .stellar, .obstinate, .galactic, .precess => list(arena, stage, what),
        .info => info(arena, player),
    };
}

fn nameOf(stage: *const Stage, index: u32) []const u8 {
    return if (index == Stage.observer) "observer" else stage.bodies.items[index].name;
}

fn all(player: *const Player, index: u32) Error![]const u8 {
    const common = [_]act.Report{ .cartesian, .inertial, .brightness };
    const more: []const act.Report = if (index == Stage.observer) &.{ .zenith, .backaway, .date } else &.{ .scale, .definition, .memberships };
    var out: std.ArrayList(u8) = .empty;
    for ([_][]const act.Report{ &common, more }) |reports| for (reports) |what| {
        if (out.items.len > 0) try out.appendSlice(player.arena, "; ");
        try out.appendSlice(player.arena, try text(player, what, index, null));
    };
    return out.items;
}

/// Its place, including the effect of the objects it is a member of.
fn resultant(stage: *const Stage, index: u32) vec.Vec {
    var point = stage.bodies.items[index].values.get(.position);
    var member = index;
    for (0..limits.nesting) |_| {
        member = for (stage.bodies.items[1..], 1..) |*parent, at| {
            if (std.mem.findScalar(u32, parent.members.items, member) == null) continue;
            point = stage.placement(parent).apply(point);
            break @intCast(at);
        } else return point;
    }
    return point;
}

fn definition(arena: std.mem.Allocator, name: []const u8, body: *const Stage.Body) Error![]const u8 {
    if (body.pending_shape != null) return arena.print("{s} is still being read", .{name});
    const shape = body.shape orelse return arena.print("{s} has no definition", .{name});
    if (shape.frames.len != 1) return arena.print("{s} is an animation of {d} frames", .{ name, shape.frames.len });
    const model = shape.frames[0] orelse return arena.print("{s} has no definition", .{name});
    const counts = model.counts();
    return arena.print("{s} has {d} dots and {d} lines", .{ name, counts.dots, counts.draws });
}

fn blinks(arena: std.mem.Allocator, stage: *const Stage) Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(arena, "blink:");
    for (0..std.math.maxInt(u8) + 1) |group| {
        const blink = stage.blinks.get(@intCast(group)) orelse continue;
        try out.print(arena, " {d}: {d} {d} {d};", .{ group, blink.period, blink.on, blink.offset });
    }
    return out.items;
}

/// What the original reported here is unknown.
fn info(arena: std.mem.Allocator, player: *const Player) Error![]const u8 {
    const stage = &player.stage;
    var drawn: usize = 0;
    var objects: usize = 0;
    for (stage.bodies.items[1..]) |body| {
        objects += @intFromBool(body.name.len > 0 and body.fixed == null);
        drawn += @intFromBool(body.draw_frame != null);
    }
    return arena.print("{d} objects, {d} drawn; {d} show files playing; beam {s}, lens cover {t}", .{
        objects, drawn, player.playingCount(), if (stage.beam_on) "on" else "off", stage.cover.wanted,
    });
}

fn list(arena: std.mem.Allocator, stage: *const Stage, what: act.Report) Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    const frame = std.meta.stringToEnum(act.Frame, @tagName(what));
    try out.print(arena, "{t}:", .{what});
    for (stage.bodies.items[1..]) |body| {
        if (body.fixed != null or body.name.len == 0) continue;
        const listed = if (frame) |one| body.draw_frame == one else switch (what) {
            .draw => body.draw_frame != null,
            .bodies => body.sky_body != null,
            .trails => body.trail != null,
            .locals => body.owner != null,
            else => body.owner == null,
        };
        if (listed) try out.print(arena, " {s}", .{body.name});
    }
    return out.items;
}
