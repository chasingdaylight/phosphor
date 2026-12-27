//! The orbit of a solar system body as an object, for the button that shows
//! it. Its look is a guess.
const std = @import("std");
const names = @import("names.zig");
const Model = @import("../model/Model.zig");
const Player = @import("Player.zig");
const Sky = @import("../sky/Sky.zig");
const vec = @import("../render/vec.zig");

/// Length of a line piece, in degrees seen from the body it goes around.
const piece = 2.0;
/// Limit for a body that takes too long to come around.
const most_pieces = 1000;
/// Days over which the speed is measured.
const moment = 0.001;
/// Percent.
const brightness = 50;

/// Draws the orbit, or erases it if drawn. The Sun has none.
pub fn toggle(player: *Player, name: []const u8, body: u32) error{OutOfMemory}!void {
    const stage = &player.stage;
    const which = stage.bodies.items[body].star.?;
    const parent = stage.sky.parentOf(which);
    if (parent == which) return;
    const own = try player.arena.print("orbit of {s}", .{name});
    try stage.change(.{ .declare = .{ .name = own } });
    const index = stage.find(own).?;
    if (stage.bodies.items[index].drawn != null) return stage.change(.{ .draw = .{ .body = index, .frame = null } });
    const center = (try names.goalOf(player, @tagName(parent))).?;
    const shape = try names.shapeOf(player.arena, try line(player.arena, &stage.sky, which, parent, stage.date()));
    try stage.change(.{ .go = .{ .body = index, .goal = center } });
    try stage.change(.{ .shape = .{ .body = index, .shape = shape } });
    try stage.change(.{ .draw = .{ .body = index, .frame = .stellar } });
    try stage.change(.{ .set = .{ .body = index, .prop = .brightness, .value = .{ brightness, 0, 0 } } });
}

/// One orbit from the date on, seen from the parent.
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
