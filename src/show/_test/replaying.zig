//! Plays the steps of `returning.zig` through a history, or straight into a
//! player up to a given picture, and compares the two: stepping back must
//! give the state that a new player has at that picture, bit for bit.
const std = @import("std");
const Bench = @import("Bench.zig");
const expect_same = @import("expect_same.zig");
const History = @import("../History.zig");
const inputs = @import("../input.zig");
const Step = @import("returning.zig").Step;

const testing = std.testing;

/// Seconds between two pictures.
pub const picture = 1.0 / 30.0;

pub const Run = struct {
    bench: Bench,
    /// Null: the inputs go straight to the player.
    history: ?*History = null,
    /// Pictures so far, and after how many it stops.
    pictures: usize = 0,
    max_pictures: usize = std.math.maxInt(usize),
    stopped: bool = false,

    /// `run` must not move after this.
    pub fn init(run: *Run, root: ?[]const u8, with_history: bool) !void {
        run.* = .{ .bench = undefined };
        try run.bench.init();
        if (root) |folder| {
            run.bench.library.setFolders(folder, folder, &.{});
            run.bench.player.updateLocation(run.bench.player.site);
        }
        if (with_history) run.history = try .create(testing.allocator, &run.bench.player);
    }

    pub fn deinit(run: *Run) void {
        if (run.history) |history| history.destroy();
        run.bench.deinit();
    }

    pub fn submit(run: *Run, input: inputs.Input) !void {
        if (run.stopped) return;
        _ = (if (run.history) |history| history.handleInput(input) else inputs.perform(&run.bench.player, input)) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // A line that the player refuses.
            else => false,
        };
    }

    /// One picture, or one step of a paused show.
    fn advancePicture(run: *Run, to: f64, step: bool) !void {
        if (run.pictures == run.max_pictures) run.stopped = true;
        if (run.stopped) return;
        run.pictures += 1;
        const player = &run.bench.player;
        if (run.history) |history| {
            if (!step) return history.advance(to);
            try testing.expectEqual(.moved, try history.step(to - player.time, true));
        } else if (step) try player.stepPausedTo(to) else try player.advance(to);
    }

    pub fn play(run: *Run, steps: []const Step) !void {
        const player = &run.bench.player;
        for (steps) |step| switch (step) {
            .pass => |seconds| {
                const to = player.time + seconds;
                while (player.time < to and !run.stopped) try run.advancePicture(@min(to, player.time + picture), false);
            },
            .enter => |line| try run.submit(.{ .command = line }),
            .show => |it| try run.submit(.{ .text = .{ .name = it.name, .bytes = it.text } }),
            .play => |name| try run.submit(.{ .play = .{ .name = name, .where = player.whereLive() } }),
            .press => |number| try run.submit(.{ .press = number }),
            .room => |button| try run.submit(.{ .room = .{ .button = button, .taper = player.taper } }),
            .dial => |it| try run.submit(.{ .turn = .{ .index = it.index, .turns = it.turns, .per_turn = 100 } }),
            .step => try run.advancePicture(player.time + picture, true),
            .expect => |check| if (!run.stopped) try check(player),
        };
    }

    /// The operator holds the show, so that it can step.
    pub fn holdShow(run: *Run) !void {
        if (!run.bench.player.waitsForOperator()) try run.submit(.{ .system = .pause });
    }
};

pub const Case = struct {
    steps: []const Step,
    /// The folder of the show files, if any are played.
    root: ?[]const u8 = null,
    /// How many pictures to step back, each tried from the end.
    back: []const usize = &.{ 1, 2, 3, 10, 45, 61, 100, 1000 },
};

/// The player of the history as it would be without the pause that shows an
/// earlier moment.
fn expectSame(wanted: *const Run, got: *Run) !void {
    const history = got.history.?;
    const player = &got.bench.player;
    const shown = .{ player.paused, player.pause_left };
    if (history.isSteppedBack()) {
        player.paused = history.saved_pace.paused;
        player.pause_left = history.saved_pace.pause_left;
    }
    defer player.paused, player.pause_left = shown;
    try expect_same.players(&wanted.bench.player, player);
}

/// Plays the case and holds it, then steps back and forward again.
pub fn expectSteps(case: Case) !void {
    var straight: Run = undefined;
    try straight.init(case.root, false);
    defer straight.deinit();
    try straight.play(case.steps);
    try straight.holdShow();
    var stepped: Run = undefined;
    try stepped.init(case.root, true);
    defer stepped.deinit();
    try stepped.play(case.steps);
    try stepped.holdShow();
    try expect_same.players(&straight.bench.player, &stepped.bench.player);
    const history = stepped.history.?;
    const kept = history.journal.times.items.len;
    const end = history.journal.end();
    for (case.back) |wish| {
        errdefer std.debug.print("{d} steps back of {d} pictures\n", .{ wish, kept });
        for (0..wish) |_| {
            const before = history.place.pictures;
            const wanted: History.Stepped = if (before == 0) .at_start else .moved;
            try testing.expectEqual(wanted, try history.step(picture, false));
            try testing.expect(history.place.pictures < before or before == 0);
        }
        try testing.expect(history.takeJumped());
        const count = kept - history.place.pictures;
        var fresh: Run = undefined;
        try fresh.init(case.root, false);
        defer fresh.deinit();
        fresh.max_pictures = stepped.pictures - count;
        try fresh.play(case.steps);
        try fresh.holdShow();
        try expectSame(&fresh, &stepped);
        // Forward again through the journal, not beyond it.
        for (0..count) |_| {
            if (history.isSteppedBack()) try testing.expectEqual(.moved, try history.step(picture, true));
        }
        try testing.expectEqual(end, history.place);
        try testing.expectEqual(end, history.journal.end());
        try expect_same.players(&straight.bench.player, &stepped.bench.player);
    }
}
