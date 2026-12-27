//! The orbit of a body of the solar system as an object, for the button
//! that shows it. What it looked like is a guess.
const std = @import("std");
const names = @import("names.zig");
const Model = @import("../model/Model.zig");
const Player = @import("Player.zig");
const Sky = @import("../sky/Sky.zig");
const Stage = @import("Stage.zig");
const vec = @import("../render/vec.zig");

/// Of the line, in degrees as seen from the body it goes around.
const piece = 2.0;
/// Of a body that takes too long to come around.
const most_pieces = 1000;
/// The days in which the speed is measured.
const moment = 0.001;
/// Percent.
const brightness = 50;

/// Draws the orbit, or erases it. The Sun has none.
pub fn toggle(player: *Player, name: []const u8, body: u32) error{OutOfMemory}!void {
    const stage = &player.stage;
    const which = stage.bodies.items[body].star.?;
    const parent = stage.sky.parentOf(which);
    if (parent == which) return;
    const index = try stage.declare(try player.arena.print("orbit of {s}", .{name}));
    if (stage.bodies.items[index].drawn != null) {
        stage.bodies.items[index].drawn = null;
        return;
    }
    const center = (try names.goalOf(player, @tagName(parent))).?;
    const jed = stage.bodies.items[Stage.observer].values.get(.date)[0];
    try stage.goTo(index, center, null, 0);
    const orbit = &stage.bodies.items[index];
    orbit.shape = try names.shapeOf(player.arena, try line(player.arena, &stage.sky, which, parent, jed));
    orbit.drawn = .stellar;
    orbit.lit = true;
    orbit.values.set(.brightness, .{ brightness, 0, 0 });
}

/// Once around, from the date on, seen from the parent.
fn line(arena: std.mem.Allocator, sky: *const Sky, which: Sky.Name, parent: Sky.Name, start: f64) error{OutOfMemory}!Model {
    var records: std.ArrayList(Model.Record) = .empty;
    var jed = start;
    var turned: f64 = 0;
    const from = placeAt(sky, which, parent, start);
    try records.append(arena, .{ .kind = .move, .point = .{ .pos = from, .brightness = 1 } });
    while (turned < 360 - piece and records.items.len < most_pieces) {
        const place = placeAt(sky, which, parent, jed);
        const next = placeAt(sky, which, parent, jed + moment);
        const angle = std.math.atan2(vec.length(vec.cross(place, next)), vec.dot(place, next));
        if (!(angle > 0)) break;
        jed += moment * std.math.degreesToRadians(piece) / angle;
        turned += piece;
        try records.append(arena, .{ .kind = .draw, .point = .{ .pos = placeAt(sky, which, parent, jed), .brightness = 1 } });
    }
    if (turned >= 360 - piece) try records.append(arena, .{ .kind = .draw, .point = .{ .pos = from, .brightness = 1 } });
    var model: Model = .init(arena);
    model.records = records.items;
    return model;
}

fn placeAt(sky: *const Sky, which: Sky.Name, parent: Sky.Name, jed: f64) vec.Vec {
    return vec.sub(sky.position(which, jed), sky.position(parent, jed));
}
