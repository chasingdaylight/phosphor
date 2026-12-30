//! Lets a paused show step backward and forward. It keeps snapshots of the
//! player, close together for the last minute and further apart before, and
//! a journal of all that came in from outside since the first of them. To go
//! back, it restores the newest snapshot before that moment and replays the
//! journal from there. The first snapshot is taken when the program starts
//! and after every reset: nothing can step back beyond it.
//!
//! The window gives every input to `do`, `advance`, or `step`, not to the
//! player. An input while stepped back discards what came after that moment,
//! as in an undo history.
const std = @import("std");
const usual = @import("../constants/history.zig");
const inputs = @import("input.zig");
const Journal = @import("Journal.zig");
const Player = @import("Player.zig");
const Snapshot = @import("Snapshot.zig");

const History = @This();

pub const Input = inputs.Input;
pub const Error = inputs.Error;

/// Why the first snapshot was taken.
pub const Why = enum { start, reset, taken_over, settings };

pub const Rules = struct {
    spacing: f64 = usual.spacing,
    recent: f64 = usual.recent,
    old_spacing: f64 = usual.old_spacing,
    snapshot_bytes: usize = usual.snapshot_bytes,
};

pub const Mark = struct {
    snapshot: Snapshot,
    place: Journal.Place,
    /// Operator time and stage time.
    at: f64,
    now: f64,
    bytes: usize,
};

const Jog = struct {
    /// Operator time where the turning began, and where it left the player.
    from: f64,
    at: f64,
    /// Turns since then, clockwise; one is a second.
    turns: f64 = 0,
};

pub const Stepped = enum {
    moved,
    /// Nothing is before the first snapshot.
    at_start,
    /// Only a show that stands paused steps.
    not_paused,
};

gpa: std.mem.Allocator,
player: *Player,
journal: Journal,
rules: Rules = .{},
/// The first is the anchor; ascending.
marks: std.ArrayList(Mark) = .empty,
why: Why = .start,
/// Where the player is in the journal: at its end, unless stepped back.
place: Journal.Place = .{},
/// While stepped back, the player stands paused; this is how the show was
/// paused at that moment.
pace: struct { paused: bool = false, nap: ?f64 = null } = .{},
/// What `restore` builds the state in.
spare: Player,
/// The player went to another moment: whoever follows the stage needs all
/// of it.
jumped: bool = false,
/// The jog wheel is being turned.
jog: ?Jog = null,

/// Attaches itself to the player. Free it with `destroy`.
pub fn create(gpa: std.mem.Allocator, player: *Player) error{OutOfMemory}!*History {
    const history = try gpa.create(History);
    history.* = .{ .gpa = gpa, .player = player, .journal = .init(gpa), .spare = Snapshot.blank() };
    player.journal = &history.journal;
    return history;
}

pub fn destroy(history: *History) void {
    history.player.journal = null;
    history.drop();
    history.marks.deinit(history.gpa);
    history.journal.deinit();
    history.gpa.destroy(history);
}

fn drop(history: *History) void {
    for (history.marks.items) |*mark| mark.snapshot.deinit(history.gpa);
    history.marks.clearRetainingCapacity();
    history.journal.clear();
    history.place = .{};
}

/// Forgets everything and begins with the player as it is now.
pub fn startOver(history: *History, why: Why) error{OutOfMemory}!void {
    try history.leave();
    history.drop();
    history.why = why;
    try history.take();
}

fn ready(history: *History) error{OutOfMemory}!void {
    if (history.marks.items.len > 0) return;
    // What came before is part of the first snapshot.
    history.drop();
    try history.take();
}

fn take(history: *History) error{OutOfMemory}!void {
    const player = history.player;
    try history.marks.ensureUnusedCapacity(history.gpa, 1);
    const snapshot: Snapshot = try .take(history.gpa, player);
    history.marks.appendAssumeCapacity(.{ .snapshot = snapshot, .place = history.place, .at = player.time, .now = player.stage.now, .bytes = snapshot.bytes() });
    history.thin();
}

fn remove(history: *History, index: usize) void {
    var gone = history.marks.orderedRemove(index);
    gone.snapshot.deinit(history.gpa);
}

/// Bytes of the snapshots after the anchor.
pub fn snapshotBytes(history: *const History) usize {
    var sum: usize = 0;
    for (history.marks.items[@min(1, history.marks.items.len)..]) |it| sum += it.bytes;
    return sum;
}

/// Drops the snapshots that are too close together for their age, and more
/// if they take too much memory. The anchor stays.
fn thin(history: *History) void {
    const rules = &history.rules;
    const marks = &history.marks;
    const now = history.player.time;
    var last = marks.items[0].at;
    var index: usize = 1;
    while (index < marks.items.len) {
        const at = marks.items[index].at;
        if (now - at > rules.recent and at - last < rules.old_spacing) {
            history.remove(index);
            continue;
        }
        last = at;
        index += 1;
    }
    while (marks.items.len > 1 and history.snapshotBytes() > rules.snapshot_bytes) {
        // The one that leaves the smallest gap; the newest goes last.
        var best: usize = 1;
        var least = std.math.inf(f64);
        for (marks.items[1 .. marks.items.len - 1], 1..) |_, i| {
            const gap = marks.items[i + 1].at - marks.items[i - 1].at;
            if (gap < least) {
                least = gap;
                best = i;
            }
        }
        history.remove(best);
    }
}

/// The player is at an earlier moment than the end of the journal.
pub fn behind(history: *const History) bool {
    return history.place.pictures < history.journal.times.items.len;
}

/// Operator time at the end of the journal.
pub fn endTime(history: *const History) f64 {
    return history.timeAfter(history.journal.times.items.len);
}

/// Operator time of the anchor; the player cannot step back beyond it.
pub fn startTime(history: *const History) f64 {
    return if (history.marks.items.len > 0) history.marks.items[0].at else history.player.time;
}

fn timeAfter(history: *const History, pictures: usize) f64 {
    return if (pictures == 0) history.startTime() else history.journal.times.items[pictures - 1];
}

/// After an input or a picture at the end of the journal.
fn settle(history: *History) error{OutOfMemory}!void {
    history.place = history.journal.end();
    if (history.journal.reset) return history.startOver(.reset);
    const marks = history.marks.items;
    if (history.player.time - marks[marks.len - 1].at >= history.rules.spacing) try history.take();
}

/// Runs everything due up to operator time `to`. Does nothing while stepped
/// back: that moment stands still.
pub fn advance(history: *History, to: f64) error{OutOfMemory}!void {
    try history.ready();
    if (history.behind()) return;
    try history.journal.pass(to, false);
    try history.player.advance(to);
    try history.settle();
}

/// Gives an input to the player and keeps it. What it returns, and its
/// errors, are those of `input.perform`.
pub fn do(history: *History, input: Input) Error!bool {
    const player = history.player;
    try history.ready();
    try history.leave();
    if (input == .enter) {
        if (!try player.enter(input.enter)) return false;
        try history.journal.keep(player, .{ .directory = player.whereLive().directory });
        try history.settle();
        return true;
    }
    const mine = try inputs.owned(player.arena, input);
    try history.journal.keep(player, mine);
    const done = inputs.perform(player, mine);
    try history.settle();
    return done;
}

/// The same for an input that is no typed line: no error but for memory.
pub fn give(history: *History, input: Input) error{OutOfMemory}!bool {
    return history.do(input) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => false,
    };
}

/// Turns a dial clockwise. True if it changed anything.
pub fn turn(history: *History, index: usize, turns: f64, per_turn: f64) error{OutOfMemory}!bool {
    return history.give(.{ .turn = .{ .index = index, .turns = turns, .per_turn = per_turn } });
}

/// Turns the jog wheel clockwise: it steps the show while it stands paused,
/// one second of pictures per turn, and does nothing otherwise. True if the
/// show moved. That is no input, so it discards nothing.
pub fn turnWheel(history: *History, turns: f64) error{OutOfMemory}!bool {
    const player = history.player;
    if (!player.stands()) {
        history.jog = null;
        return false;
    }
    if (history.jog == null or history.jog.?.at != player.time) history.jog = .{ .from = player.time, .at = player.time };
    const jog = &history.jog.?;
    jog.turns += turns;
    // Whole pictures from where the turning began, so that nothing adds up.
    const each = player.pictureSeconds();
    const pictures = @trunc(jog.turns / each + std.math.copysign(@as(f64, 1e-9), jog.turns));
    const moved = try history.stepTo(jog.from + pictures * each);
    jog.at = player.time;
    return moved;
}

/// How many pictures the player is before the end of the journal.
pub fn back(history: *const History) usize {
    return history.journal.times.items.len - history.place.pictures;
}

/// Shapes read in the background go to the player, unless it is stepped back:
/// then they wait. True if an object has a new shape.
pub fn poll(history: *History) error{OutOfMemory}!bool {
    const ahead = history.player.ahead orelse return false;
    if (history.behind()) return false;
    try history.ready();
    const changed = try ahead.poll(history.player);
    history.place = history.journal.end();
    return changed;
}

/// Ends the pause that only shows an earlier moment.
fn release(history: *History) void {
    if (!history.behind()) return;
    history.player.paused = history.pace.paused;
    history.player.nap = history.pace.nap;
}

/// Makes the moment the player is at the end of the journal: what came
/// later is discarded, but for the shapes that were read since, which
/// arrive now. The operator holds the show there.
fn leave(history: *History) error{OutOfMemory}!void {
    if (!history.behind()) return;
    const player = history.player;
    const journal = &history.journal;
    var arrived: std.ArrayList(Input) = .empty;
    defer arrived.deinit(history.gpa);
    for (journal.entries.items[history.place.entries..]) |entry| {
        if (entry.input == .arrival) try arrived.append(history.gpa, entry.input);
    }
    history.release();
    journal.cut(history.place);
    while (history.marks.items[history.marks.items.len - 1].place.pictures > history.place.pictures) history.remove(history.marks.items.len - 1);
    try journal.keep(player, .stand);
    inputs.stand(player);
    for (arrived.items) |it| _ = try player.arrive(it.arrival.number, it.arrival.shape, it.arrival.name);
    history.place = journal.end();
}

/// Steps a show that stands paused by about `seconds`, to the nearest
/// picture that was shown, or beyond the end of the journal by that much.
pub fn step(history: *History, seconds: f64, forward: bool) error{OutOfMemory}!Stepped {
    const player = history.player;
    if (!player.stands()) return .not_paused;
    try history.ready();
    const here = history.place.pictures;
    const last = history.journal.times.items.len;
    if (forward and here == last) {
        const to = player.time + seconds;
        try history.journal.pass(to, true);
        try player.stepPausedTo(to);
        try history.settle();
        return .moved;
    }
    if (!forward and here == 0) return .at_start;
    const wanted = player.time + if (forward) seconds else -seconds;
    const pictures = if (forward) history.nearest(wanted, here + 1, last) else history.nearest(wanted, 0, here - 1);
    try history.goTo(pictures);
    return .moved;
}

/// Steps the paused show to the picture nearest to an operator time, or
/// beyond the last one. True if it moved.
fn stepTo(history: *History, wanted: f64) error{OutOfMemory}!bool {
    const player = history.player;
    try history.ready();
    const here = history.place.pictures;
    const last = history.journal.times.items.len;
    const near = history.nearest(wanted, 0, last);
    if (near != here) {
        try history.goTo(near);
        return true;
    }
    if (here < last or wanted - player.time < 0.5 * player.pictureSeconds()) return false;
    try history.journal.pass(wanted, true);
    try player.stepPausedTo(wanted);
    try history.settle();
    return true;
}

/// The number of pictures from `least` to `most` after which the operator
/// time was nearest to `wanted`.
fn nearest(history: *const History, wanted: f64, least: usize, most: usize) usize {
    var low = least;
    var high = most;
    // The first that is not before `wanted`.
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (history.timeAfter(middle) < wanted) low = middle + 1 else high = middle;
    }
    if (low > least and wanted - history.timeAfter(low - 1) <= history.timeAfter(low) - wanted) return low - 1;
    return low;
}

/// Takes the player to the moment after so many pictures of the journal:
/// back from the newest snapshot before it, forward from where it is.
/// After an error the player is at a moment before that one, and the history
/// begins there.
fn goTo(history: *History, pictures: usize) error{OutOfMemory}!void {
    const player = history.player;
    const journal = &history.journal;
    const target = journal.placeAfter(pictures);
    var start = history.place;
    if (pictures < start.pictures) {
        var from = history.marks.items.len - 1;
        while (history.marks.items[from].place.pictures > pictures) from -= 1;
        const mark = &history.marks.items[from];
        mark.snapshot.restore(player, &history.spare) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // Cannot happen: only a restore removes messages.
            error.MessagesGone => return history.startOver(.start),
        };
        start = mark.place;
    } else {
        // Forward from here: a later snapshot has messages that are gone.
        history.release();
    }
    history.jumped = true;
    errdefer history.drop();
    // Nothing of the replay goes out: no changes to the renderer, and no
    // files are read.
    const record = player.stage.record;
    const ahead = player.ahead;
    player.stage.record = null;
    player.ahead = null;
    journal.replay = .{ .next = start.entries, .end = target.entries };
    defer {
        player.stage.record = record;
        player.ahead = ahead;
        journal.replay = null;
    }
    const replay = &journal.replay.?;
    var picture = start.pictures;
    while (true) {
        while (replay.next < replay.end and journal.entries.items[replay.next].before <= picture) {
            const input = journal.entries.items[replay.next].input;
            replay.next += 1;
            _ = inputs.perform(player, input) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                // A line that was refused then is refused again.
                else => false,
            };
        }
        if (picture == pictures) break;
        const to = journal.times.items[picture];
        if (journal.isStep(picture)) try player.stepPausedTo(to) else try player.advance(to);
        picture += 1;
    }
    history.place = target;
    history.pace = .{ .paused = player.paused, .nap = player.nap };
    if (history.behind()) {
        player.paused = true;
        player.nap = null;
    }
}

/// True once after the player went to another moment.
pub fn takeJumped(history: *History) bool {
    defer history.jumped = false;
    return history.jumped;
}

/// Whether a file waits for a time code, which a step does not end.
pub fn waitsForCode(history: *const History) bool {
    for (history.player.runners.items) |runner| {
        if (runner.held) |until| if (until > history.player.stage.now) return true;
    }
    return false;
}
