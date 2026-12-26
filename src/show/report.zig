//! The text of the `show` commands that report on the stage.
const std = @import("std");
const act = @import("Action.zig");
const Stage = @import("Stage.zig");

fn hours(degrees: f64) f64 {
    return @mod(degrees, 360) / 15;
}

/// Null for a report that is not made yet.
pub fn text(arena: std.mem.Allocator, stage: *const Stage, what: act.Report, index: u32) error{OutOfMemory}!?[]const u8 {
    const body = &stage.bodies.items[index];
    const name = if (index == Stage.observer) "observer" else body.name;
    const position = body.values.get(.position);
    const attitude = body.values.get(.attitude);
    const scale = body.values.get(.scale);
    const eye = stage.bodies.items[Stage.observer].values;
    const zenith = eye.get(.zenith);
    return switch (what) {
        .showtime => try arena.print("show time {d}:{d:0>5.2}", .{ @as(u64, @intFromFloat(stage.now / 60)), @mod(stage.now, 60) }),
        .date, .jed => try arena.print("date {d:.5} JED", .{eye.get(.date)[0]}),
        .zenith => try arena.print("zenith {d:.3} {d:.3} {d:.3}", .{ zenith[0], zenith[1], zenith[2] }),
        .backaway => try arena.print("backaway {d}", .{eye.get(.backaway)[0]}),
        .cartesian => try arena.print("{s} cartesian {d} {d} {d}", .{ name, position[0], position[1], position[2] }),
        .inertial => try arena.print("{s} inertial {d:.4}h {d:.4} {d:.4}", .{ name, hours(attitude[0]), attitude[1], attitude[2] }),
        .brightness => try arena.print("{s} brightness {d:.1}", .{ name, body.values.get(.brightness)[0] }),
        .scale => try arena.print("{s} scale {d} {d} {d}", .{ name, scale[0], scale[1], scale[2] }),
        .globals, .stellar, .obstinate, .galactic, .precess => try list(arena, stage, what),
        .other => null,
    };
}

fn list(arena: std.mem.Allocator, stage: *const Stage, what: act.Report) error{OutOfMemory}![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    const frame = std.meta.stringToEnum(act.Frame, @tagName(what));
    try out.appendSlice(arena, @tagName(what));
    try out.append(arena, ':');
    for (stage.bodies.items[1..]) |body| {
        if (frame != null and body.drawn != frame) continue;
        try out.append(arena, ' ');
        try out.appendSlice(arena, body.name);
    }
    return out.items;
}
