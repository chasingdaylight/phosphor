//! Finds the objects that the names in a show mean, and creates them if
//! needed.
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

/// The object of that name. Those of the standard library need no
/// declaration.
pub fn object(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (player.stage.findIn(name, player.scope)) |index| return index;
    if (try standardObject(player, name)) |index| return index;
    try player.note("unknown object: {s}", .{name});
    return null;
}

/// What to go to or face: a star comes before an object of the same name.
pub fn goalOf(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if ((try player.library.starTable()).find(name)) |star| return try fixedStar(player, name, star);
    if (player.stage.findIn(name, player.scope)) |index| return index;
    return if (Sky.Name.find(name)) |body| try declareSkyBody(player, name, body) else null;
}

/// A star in two words; adds a note and returns null if unknown.
pub fn starBy(player: *Player, words: act.Star) error{OutOfMemory}!?u32 {
    const name = try player.arena.print("{s} {s}", .{ words[0], words[1] });
    const stars = try player.library.starTable();
    if (stars.find(name)) |star| return try fixedStar(player, name, star);
    try player.note("unknown star: {s}", .{name});
    return null;
}

/// A star as something to go to or face. No show object can have its name.
fn fixedStar(player: *Player, name: []const u8, star: *const Stars.Star) error{OutOfMemory}!u32 {
    const index = try declareObject(player, try player.arena.print("star {s}", .{name}), null);
    try player.stage.change(.{ .fixed = .{ .body = index, .place = star.place } });
    return index;
}

/// A body of the solar system by its name.
pub fn skyBodyOf(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    const index = try goalOf(player, name);
    if (index != null and player.stage.bodies.items[index.?].sky_body != null) return index;
    try player.note("unknown body: {s}", .{name});
    return null;
}

/// Creates the standard Digistar object of that name, if there is one.
fn standardObject(player: *Player, name: []const u8) error{OutOfMemory}!?u32 {
    if (Sky.Name.find(name)) |which| return try declareSkyBody(player, name, which);
    const shape = try standardShape(player, name);
    if (shape == null and !reserved.has(name)) return null;
    const index = try declareObject(player, name, null);
    try player.stage.change(.{ .shape = .{ .body = index, .shape = shape } });
    try player.stage.change(.{ .builtin = index });
    return index;
}

fn standardShape(player: *Player, name: []const u8) error{OutOfMemory}!?*const Stage.Shape {
    return player.library.shape(try player.arena.print("ad:{s}", .{reserved.modelOf(name)}), .{ .real_folder = "." });
}

/// Declaring a standard object does not empty it. An object that a file
/// declares for itself under such a name starts with the same shape, but
/// there is only one of each solar system body.
pub fn declare(player: *Player, name: []const u8, global: bool) error{OutOfMemory}!void {
    if (global or Sky.Name.find(name) != null) {
        if (player.stage.find(name) == null and try standardObject(player, name) == null) _ = try declareObject(player, name, null);
        return;
    }
    if (player.stage.findOf(name, player.scope) != null) return;
    const index = try declareObject(player, name, player.scope);
    try player.stage.change(.{ .shape = .{ .body = index, .shape = try standardShape(player, name) } });
}

fn declareObject(player: *Player, name: []const u8, owner: ?u32) error{OutOfMemory}!u32 {
    try player.stage.change(.{ .declare = .{ .name = try player.arena.dupe(u8, name), .owner = owner } });
    return player.stage.findOf(name, owner).?;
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

/// A body of the solar system. What the Digistar showed for it is unknown; a
/// dot, until the show says otherwise.
fn declareSkyBody(player: *Player, name: []const u8, which: Sky.Name) error{OutOfMemory}!u32 {
    const index = try declareObject(player, name, null);
    try player.stage.change(.{ .star = .{ .body = index, .which = which } });
    try player.stage.change(.{ .shape = .{ .body = index, .shape = try player.library.shape("ad:dot", .{ .real_folder = "." }) } });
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
