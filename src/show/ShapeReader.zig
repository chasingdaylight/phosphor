//! Reads models and animations in the background, so the window stays
//! responsive: those of a show file from its start, those due now first. An
//! object keeps its old shape until the new one is there.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const Library = @import("Library.zig");
const Player = @import("Player.zig");
const Shape = @import("Stage.zig").Shape;

const ShapeReader = @This();

const ShapeRequest = struct { number: u32, name: []const u8, where: Library.Where, key: []const u8 };
const ReadResult = struct { shape: ?*const Shape = null, remarks: []const []const u8 = &.{} };

pub const Answer = union(enum) {
    /// Null if not found or unreadable.
    known: ?*const Shape,
    /// The number the shape will arrive under.
    later: u32,
};

/// The library of the player; receives what was read.
library: *Library,
/// The library of the reader, with the same folders. Owns the shapes.
reader_library: Library,
/// The version of `library` that `reader_library` matches.
version: u32,
queue: std.ArrayList(ShapeRequest) = .empty,
/// What is being read now.
batch: [limits.read_ahead]ShapeRequest = undefined,
results: [limits.read_ahead]ReadResult = undefined,
size: usize = 0,
/// How many of `batch` are read, and how many of those were handed on.
read_count: std.atomic.Value(usize) = .init(0),
delivered_count: usize = 0,
last_number: u32 = 0,
stopping: std.atomic.Value(bool) = .init(false),
work: ?std.Io.Future(void) = null,

pub fn init(library: *Library) error{OutOfMemory}!ShapeReader {
    var ahead: ShapeReader = .{ .library = library, .reader_library = .init(library.gpa, library.io, library.root, library.ad), .version = library.version };
    try ahead.syncWithLibrary();
    return ahead;
}

/// Nothing that was read may be used after this.
pub fn deinit(ahead: *ShapeReader) void {
    ahead.stopping.store(true, .release);
    if (ahead.work) |*work| work.cancel(ahead.reader_library.io);
    ahead.queue.deinit(ahead.reader_library.gpa);
    ahead.reader_library.deinit();
}

/// Copies the folders and settings of the library.
fn syncWithLibrary(ahead: *ShapeReader) error{OutOfMemory}!void {
    const from = ahead.library;
    const own = &ahead.reader_library;
    own.setFolders(from.root, if (from.onlyBuiltIn()) "" else from.ad, from.aliases);
    own.chooseStars(from.star_choice);
    var files = from.edited.keyIterator();
    while (files.next()) |file| try own.edited.put(own.arena.allocator(), file.*, {});
    ahead.version = from.version;
}

/// The shape, or the promise of it. `due` shapes go before those only read
/// ahead. From then on `ahead` must not move, and the names must stay.
pub fn requestShape(ahead: *ShapeReader, name: []const u8, where: Library.Where, due: bool) error{OutOfMemory}!Answer {
    const key = try ahead.library.keyOf(name, where) orelse return .{ .known = null };
    if (ahead.library.shapes.get(key)) |known| return .{ .known = known };
    const gpa = ahead.reader_library.gpa;
    if (ahead.version == ahead.library.version) for (ahead.batch[ahead.delivered_count..ahead.size]) |each| {
        if (std.mem.eql(u8, each.key, key)) return .{ .later = each.number };
    };
    const request: ShapeRequest = for (ahead.queue.items, 0..) |each, i| {
        if (!std.mem.eql(u8, each.key, key)) continue;
        if (!due) return .{ .later = each.number };
        break ahead.queue.orderedRemove(i);
    } else blk: {
        ahead.last_number += 1;
        break :blk .{ .number = ahead.last_number, .name = name, .where = where, .key = key };
    };
    if (due) try ahead.queue.insert(gpa, 0, request) else try ahead.queue.append(gpa, request);
    return .{ .later = request.number };
}

/// Hands on what was read and continues reading. True if an object has a new
/// shape.
pub fn poll(ahead: *ShapeReader, player: *Player) error{OutOfMemory}!bool {
    var changed = false;
    const ready = ahead.read_count.load(.acquire);
    while (ahead.delivered_count < ready) : (ahead.delivered_count += 1) {
        const request = ahead.batch[ahead.delivered_count];
        if (ahead.version != ahead.library.version) {
            // The files may have changed.
            try ahead.queue.append(ahead.reader_library.gpa, request);
            continue;
        }
        const result = ahead.results[ahead.delivered_count];
        try ahead.library.shapes.put(ahead.library.gpa, request.key, result.shape);
        for (result.remarks) |words| try ahead.library.remark(words);
        if (try player.receiveShape(request.number, result.shape, request.name)) changed = true;
    }
    if (ahead.delivered_count == ahead.size) try ahead.start();
    try player.forwardRemarks();
    return changed;
}

fn start(ahead: *ShapeReader) error{OutOfMemory}!void {
    if (ahead.work) |*work| work.await(ahead.reader_library.io);
    ahead.work = null;
    ahead.delivered_count = 0;
    ahead.size = @min(ahead.queue.items.len, ahead.batch.len);
    ahead.read_count.store(0, .release);
    if (ahead.size == 0) return;
    if (ahead.version != ahead.library.version) try ahead.syncWithLibrary();
    @memcpy(ahead.batch[0..ahead.size], ahead.queue.items[0..ahead.size]);
    ahead.queue.replaceRangeAssumeCapacity(0, ahead.size, &.{});
    ahead.work = ahead.reader_library.io.concurrent(run, .{ahead}) catch {
        // Read it here instead; the window waits.
        return ahead.run();
    };
}

fn run(ahead: *ShapeReader) void {
    for (ahead.batch[0..ahead.size], ahead.results[0..ahead.size], 1..) |request, *result, count| {
        if (ahead.stopping.load(.acquire)) return;
        result.* = ahead.read(request) catch .{};
        ahead.read_count.store(count, .release);
    }
}

fn read(ahead: *ShapeReader, request: ShapeRequest) error{OutOfMemory}!ReadResult {
    const own = &ahead.reader_library;
    const shape = try own.shape(request.name, request.where);
    defer own.remarks.clearRetainingCapacity();
    return .{ .shape = shape, .remarks = try own.arena.allocator().dupe([]const u8, own.remarks.items) };
}
