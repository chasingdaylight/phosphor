//! Finds, and makes if need be, the objects that a show's names mean.
const std = @import("std");
const act = @import("Action.zig");
const check = @import("check.zig");
const glyphs = @import("glyphs.zig");
const reserved = @import("reserved.zig");
const Model = @import("../model/Model.zig");
const Player = @import("Player.zig");
const Sky = @import("../sky/Sky.zig");
const Stage = @import("Stage.zig");
const Stars = @import("../sky/Stars.zig");

/// The object of that name. The standard library's objects exist
/// without a declaration.
pub fn object(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (player.stage.findIn(name, player.scope)) |index| return index;
    if (try standard(player, name)) |index| return index;
    try player.note("unknown object: {s}", .{name});
    return null;
}

/// What something goes to or faces: a star comes before an object of the
/// same name.
pub fn goalOf(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if ((try player.library.starTable()).find(name)) |star| return try fixedStar(player, name, star);
    if (player.stage.findIn(name, player.scope)) |index| return index;
    return if (Sky.Name.find(name)) |body| try heavenly(player, name, body) else null;
}

/// A star by two words; a note, and null, if it is not known.
pub fn starBy(player: *Player, words: act.Star) error{OutOfMemory}!?u32 {
    const name = try player.arena.print("{s} {s}", .{ words[0], words[1] });
    const stars = try player.library.starTable();
    if (stars.find(name)) |star| return try fixedStar(player, name, star);
    try player.note("unknown star: {s}", .{name});
    return null;
}

/// A star as something to go to or face. No object of a show can have
/// its name.
fn fixedStar(player: *Player, name: []const u8, star: *const Stars.Star) error{OutOfMemory}!u32 {
    const index = try player.stage.declare(try player.arena.print("star {s}", .{name}));
    const body = &player.stage.bodies.items[index];
    body.fixed = star.place;
    body.values.set(.position, star.place);
    return index;
}

/// A body of the solar system by its name.
pub fn starOf(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    const index = try goalOf(player, name);
    if (index != null and player.stage.bodies.items[index.?].star != null) return index;
    try player.note("unknown body: {s}", .{name});
    return null;
}

/// Makes an object that the Digistar had from the start, if there is one
/// of that name.
fn standard(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (Sky.Name.find(name)) |which| return try heavenly(player, name, which);
    const shape = try standardShape(player, name);
    if (shape == null and !reserved.has(name)) return null;
    const index = try player.stage.declare(name);
    const body = &player.stage.bodies.items[index];
    body.shape = shape;
    body.builtin = true;
    return index;
}

fn standardShape(player: *Player, name: []const u8) error{OutOfMemory}!?*const Stage.Shape {
    return player.library.shape(try player.arena.print("ad:{s}", .{reserved.modelOf(name)}), .{ .beside = "." });
}

/// Declaring what is there from the start does not empty it. A file's own
/// object of such a name begins with the same shape; but there is only
/// one of each body of the solar system.
pub fn declare(player: *Player, name: []const u8, global: bool) error{OutOfMemory}!void {
    if (global or Sky.Name.find(name) != null) {
        if (player.stage.find(name) == null and try standard(player, name) == null) _ = try player.stage.declare(name);
        return;
    }
    if (player.stage.findOf(name, player.scope) != null) return;
    const index = try player.stage.declareFor(name, player.scope);
    player.stage.bodies.items[index].shape = try standardShape(player, name);
}

/// Which names need no declaration.
pub fn known(player: *Player) check.Known {
    return .{ .context = player, .has = isKnown };
}

fn isKnown(context: *anyopaque, name: []const u8, star: bool) error{OutOfMemory}!bool {
    const player: *Player = @ptrCast(@alignCast(context));
    if (Sky.Name.find(name) != null) return true;
    return star and (try player.library.starTable()).find(name) != null;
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
    return index;
}

/// The body a command acts on: the observer if it names none.
pub fn actor(player: *Player, target: ?[]const u8) error{OutOfMemory}!?u32 {
    return if (target) |name| object(player, name) else Stage.observer;
}

pub fn textShape(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}!*const Stage.Shape {
    return shapeOf(arena, try glyphs.model(arena, text));
}

pub fn shapeOf(arena: std.mem.Allocator, model: Model) error{OutOfMemory}!*const Stage.Shape {
    const kept = try arena.create(Model);
    kept.* = model;
    const frames = try arena.alloc(?*const Model, 1);
    frames[0] = kept;
    const shape = try arena.create(Stage.Shape);
    shape.* = .{ .frames = frames };
    return shape;
}
