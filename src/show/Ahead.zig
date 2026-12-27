//! Reads models and animations in the background, so the window stays
//! responsive: those of a show file from its start, those due now first. An
//! object keeps its old shape until the new one is there.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const Library = @import("Library.zig");
const Player = @import("Player.zig");
const Shape = @import("Stage.zig").Shape;

const Ahead = @This();

const Wanted = struct { number: u32, name: []const u8, where: Library.Where, key: []const u8 };
const Got = struct { shape: ?*const Shape = null, remarks: []const []const u8 = &.{} };

pub const Answer = union(enum) {
    /// Null if not found or unreadable.
    known: ?*const Shape,
    /// The number the shape will arrive under.
    later: u32,
};

/// The library of the player; receives what was read.
library: *Library,
/// The library of the reader, with the same folders. Owns the shapes.
own: Library,
/// The version of `library` that `own` matches.
version: u32,
queue: std.ArrayList(Wanted) = .empty,
/// What is being read now.
batch: [limits.read_ahead]Wanted = undefined,
got: [limits.read_ahead]Got = undefined,
size: usize = 0,
/// How many of `batch` are read, and how many of those were handed on.
ready: std.atomic.Value(usize) = .init(0),
taken: usize = 0,
last: u32 = 0,
leaving: std.atomic.Value(bool) = .init(false),
work: ?std.Io.Future(void) = null,

pub fn init(library: *Library) error{OutOfMemory}!Ahead {
    var ahead: Ahead = .{ .library = library, .own = .init(library.gpa, library.io, library.root, library.ad), .version = library.version };
    try ahead.follow();
    return ahead;
}

/// Nothing that was read may be used after this.
pub fn deinit(ahead: *Ahead) void {
    ahead.leaving.store(true, .release);
    if (ahead.work) |*work| work.cancel(ahead.own.io);
    ahead.queue.deinit(ahead.own.gpa);
    ahead.own.deinit();
}

/// Copies the folders and settings of the library.
fn follow(ahead: *Ahead) error{OutOfMemory}!void {
    const from = ahead.library;
    const own = &ahead.own;
    own.move(from.root, if (from.onlyBuiltIn()) "" else from.ad, from.aliases);
    own.chooseStars(from.star_choice);
    var files = from.edited.keyIterator();
    while (files.next()) |file| try own.edited.put(own.arena.allocator(), file.*, {});
    ahead.version = from.version;
}

/// The shape, or the promise of it. `due` shapes go before those only read
/// ahead. From then on `ahead` must not move, and the names must stay.
pub fn ask(ahead: *Ahead, name: []const u8, where: Library.Where, due: bool) error{OutOfMemory}!Answer {
    const key = try ahead.library.keyOf(name, where) orelse return .{ .known = null };
    if (ahead.library.shapes.get(key)) |known| return .{ .known = known };
    const gpa = ahead.own.gpa;
    if (ahead.version == ahead.library.version) for (ahead.batch[ahead.taken..ahead.size]) |each| {
        if (std.mem.eql(u8, each.key, key)) return .{ .later = each.number };
    };
    const wanted: Wanted = for (ahead.queue.items, 0..) |each, i| {
        if (!std.mem.eql(u8, each.key, key)) continue;
        if (!due) return .{ .later = each.number };
        break ahead.queue.orderedRemove(i);
    } else blk: {
        ahead.last += 1;
        break :blk .{ .number = ahead.last, .name = name, .where = where, .key = key };
    };
    if (due) try ahead.queue.insert(gpa, 0, wanted) else try ahead.queue.append(gpa, wanted);
    return .{ .later = wanted.number };
}

/// Hands on what was read and continues reading. True if an object has a new
/// shape.
pub fn poll(ahead: *Ahead, player: *Player) error{OutOfMemory}!bool {
    var changed = false;
    const ready = ahead.ready.load(.acquire);
    while (ahead.taken < ready) : (ahead.taken += 1) {
        const wanted = ahead.batch[ahead.taken];
        if (ahead.version != ahead.library.version) {
            // The files may have changed.
            try ahead.queue.append(ahead.own.gpa, wanted);
            continue;
        }
        const got = ahead.got[ahead.taken];
        try ahead.library.shapes.put(ahead.library.gpa, wanted.key, got.shape);
        for (got.remarks) |words| try ahead.library.remark(words);
        for (player.stage.bodies.items, 0..) |*body, index| {
            if (body.awaited != wanted.number) continue;
            try player.stage.change(.{ .shape = .{ .body = @intCast(index), .shape = got.shape } });
            changed = true;
            if (got.shape == null) try player.note("file not found: {s}", .{wanted.name});
        }
    }
    if (ahead.taken == ahead.size) try ahead.start();
    try player.hear();
    return changed;
}

fn start(ahead: *Ahead) error{OutOfMemory}!void {
    if (ahead.work) |*work| work.await(ahead.own.io);
    ahead.work = null;
    ahead.taken = 0;
    ahead.size = @min(ahead.queue.items.len, ahead.batch.len);
    ahead.ready.store(0, .release);
    if (ahead.size == 0) return;
    if (ahead.version != ahead.library.version) try ahead.follow();
    @memcpy(ahead.batch[0..ahead.size], ahead.queue.items[0..ahead.size]);
    ahead.queue.replaceRangeAssumeCapacity(0, ahead.size, &.{});
    ahead.work = ahead.own.io.concurrent(run, .{ahead}) catch {
        // Read it here instead; the window waits.
        return ahead.run();
    };
}

fn run(ahead: *Ahead) void {
    for (ahead.batch[0..ahead.size], ahead.got[0..ahead.size], 1..) |wanted, *got, count| {
        if (ahead.leaving.load(.acquire)) return;
        got.* = ahead.read(wanted) catch .{};
        ahead.ready.store(count, .release);
    }
}

fn read(ahead: *Ahead, wanted: Wanted) error{OutOfMemory}!Got {
    const own = &ahead.own;
    const shape = try own.shape(wanted.name, wanted.where);
    defer own.remarks.clearRetainingCapacity();
    return .{ .shape = shape, .remarks = try own.arena.allocator().dupe([]const u8, own.remarks.items) };
}
