//! All that came into a player from outside since a snapshot, in order: the
//! times of the pictures and the inputs between them. Played again from the
//! snapshot, they give the same show, whatever the clock and the files say
//! by then. While it replays, the player gets what it read back from here.
const std = @import("std");
const Player = @import("Player.zig");
const Input = @import("input.zig").Input;

const Journal = @This();

pub const Entry = struct {
    /// How many pictures came before it.
    pictures_before: usize,
    /// Operator time.
    at: f64,
    input: Input,
};

/// A point between two inputs: so many pictures and entries are before it.
pub const Place = struct { pictures: usize = 0, entries: usize = 0 };

gpa: std.mem.Allocator,
/// The lists of remarks.
arena: std.heap.ArenaAllocator,
/// Operator time after each `advance` and each step of a paused show.
times: std.ArrayList(f64) = .empty,
/// Which of `times` were steps, ascending.
steps: std.ArrayList(usize) = .empty,
entries: std.ArrayList(Entry) = .empty,
/// While replaying: the next entry, and the first that is not replayed.
replay: ?struct { next: usize, end: usize } = null,
/// The show was reset since this was last cleared.
reset: bool = false,

pub fn init(gpa: std.mem.Allocator) Journal {
    return .{ .gpa = gpa, .arena = .init(gpa) };
}

pub fn deinit(journal: *Journal) void {
    journal.times.deinit(journal.gpa);
    journal.steps.deinit(journal.gpa);
    journal.entries.deinit(journal.gpa);
    journal.arena.deinit();
}

pub fn clear(journal: *Journal) void {
    journal.times.clearRetainingCapacity();
    journal.steps.clearRetainingCapacity();
    journal.entries.clearRetainingCapacity();
    _ = journal.arena.reset(.retain_capacity);
    journal.reset = false;
}

pub fn end(journal: *const Journal) Place {
    return .{ .pictures = journal.times.items.len, .entries = journal.entries.items.len };
}

/// The place after so many pictures and the inputs that followed them.
pub fn placeAfter(journal: *const Journal, pictures: usize) Place {
    var count = journal.entries.items.len;
    while (count > 0 and journal.entries.items[count - 1].pictures_before > pictures) count -= 1;
    return .{ .pictures = pictures, .entries = count };
}

pub fn isStep(journal: *const Journal, picture: usize) bool {
    return std.mem.findScalar(usize, journal.steps.items, picture) != null;
}

/// Drops all after `place`.
pub fn truncate(journal: *Journal, place: Place) void {
    journal.times.shrinkRetainingCapacity(place.pictures);
    journal.entries.shrinkRetainingCapacity(place.entries);
    while (journal.steps.getLastOrNull()) |last| {
        if (last < place.pictures) break;
        _ = journal.steps.pop();
    }
}

/// About how much memory it takes.
pub fn bytes(journal: *const Journal) usize {
    return journal.times.capacity * @sizeOf(f64) + journal.steps.capacity * @sizeOf(usize) + journal.entries.capacity * @sizeOf(Entry) + journal.arena.queryCapacity();
}

/// Call before the player advances or steps to operator time `to`.
pub fn recordTime(journal: *Journal, to: f64, step: bool) error{OutOfMemory}!void {
    if (journal.replay != null) return;
    if (step) try journal.steps.append(journal.gpa, journal.times.items.len);
    errdefer if (step) {
        _ = journal.steps.pop();
    };
    try journal.times.append(journal.gpa, to);
}

/// Adds an input, unless it replays. What it refers to must stay.
pub fn record(journal: *Journal, player: *const Player, input: Input) error{OutOfMemory}!void {
    if (journal.replay != null) return;
    try journal.entries.append(journal.gpa, .{ .pictures_before = journal.times.items.len, .at = player.time, .input = input });
}

/// While it replays: what the player read then, if that is next. Remarks in
/// the way are made now.
pub fn takeReplayed(journal: *Journal, player: *Player, comptime tag: std.meta.Tag(Input)) error{OutOfMemory}!?@FieldType(Input, @tagName(tag)) {
    const replay = if (journal.replay) |*it| it else return null;
    while (replay.next < replay.end) {
        const input = journal.entries.items[replay.next].input;
        if (input == tag) {
            replay.next += 1;
            return @field(input, @tagName(tag));
        }
        if (input != .remarks) return null;
        replay.next += 1;
        for (input.remarks.texts) |words| try player.note("{s}", .{words});
    }
    return null;
}

/// The remarks of the library for the player to pass on now: its new ones,
/// which are kept, or while it replays, those it made at this point.
pub fn remarks(journal: *Journal, player: *Player) error{OutOfMemory}![]const []const u8 {
    if (journal.replay) |*replay| {
        if (replay.next == replay.end) return &.{};
        const input = journal.entries.items[replay.next].input;
        if (input != .remarks or input.remarks.messages != player.messages.items.len or input.remarks.now != player.stage.now) return &.{};
        replay.next += 1;
        return input.remarks.texts;
    }
    const library_remarks = &player.library.remarks;
    if (library_remarks.items.len == 0) return &.{};
    const words = try journal.arena.allocator().dupe([]const u8, library_remarks.items);
    try journal.record(player, .{ .remarks = .{ .texts = words, .messages = player.messages.items.len, .now = player.stage.now } });
    library_remarks.clearRetainingCapacity();
    return words;
}
